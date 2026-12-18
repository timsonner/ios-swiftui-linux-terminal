import Darwin
import Foundation
import LinuxTerminalCore
import Network

final class NetworkBridge: @unchecked Sendable {
    private let lock = NSLock()
    private var sessions: [Int: TCPSession] = [:]
    private let emit: @Sendable ([String: String]) -> Void

    init(emit: @escaping @Sendable ([String: String]) -> Void) {
        self.emit = emit
    }

    func reply(to request: BridgeRequest) -> [String: Any] {
        switch request.op {
        case "net.connect":
            return connect(request)
        case "net.write":
            return write(request)
        case "net.end":
            session(request.int("conn"))?.end()
            return BridgeReplies.ok(request.id, [:])
        case "net.destroy":
            session(request.int("conn"))?.destroy()
            if let id = request.int("conn") { remove(id) }
            return BridgeReplies.ok(request.id, [:])
        case "net.pause":
            session(request.int("conn"))?.pause()
            return BridgeReplies.ok(request.id, [:])
        case "net.resume":
            session(request.int("conn"))?.resume()
            return BridgeReplies.ok(request.id, [:])
        case "net.closeAll":
            closeAll()
            return BridgeReplies.ok(request.id, [:])
        default:
            return BridgeReplies.fail(request.id, "EINVAL", "unknown network op")
        }
    }

    func closeAll() {
        lock.lock()
        let all = Array(sessions.values)
        sessions.removeAll()
        lock.unlock()
        for session in all {
            session.destroy()
        }
    }

    private func connect(_ request: BridgeRequest) -> [String: Any] {
        guard let id = request.int("conn") else {
            return BridgeReplies.fail(request.id, "EINVAL", "missing connection")
        }
        let host = request.string("host") ?? ""
        let port = request.int("port") ?? 0
        guard let port16 = UInt16(exactly: port), let endpointPort = NWEndpoint.Port(rawValue: port16), port16 > 0 else {
            return BridgeReplies.fail(request.id, "EINVAL", "invalid port")
        }
        if host.isEmpty || host.contains("\0") {
            return BridgeReplies.fail(request.id, "EINVAL", "invalid host")
        }
        let connection = NWConnection(host: NWEndpoint.Host(host), port: endpointPort, using: .tcp)
        let session = TCPSession(id: id, connection: connection, emit: emit)
        lock.lock()
        let previous = sessions.removeValue(forKey: id)
        sessions[id] = session
        lock.unlock()
        previous?.destroy()
        session.start()
        return BridgeReplies.ok(request.id, ["accepted": true])
    }

    private func write(_ request: BridgeRequest) -> [String: Any] {
        guard let id = request.int("conn"), let session = session(id) else {
            return BridgeReplies.fail(request.id, "EBADF", "bad connection")
        }
        guard let text = request.string("data"), let bytes = BridgeCoding.decodeBase64(text) else {
            return BridgeReplies.fail(request.id, "EINVAL", "missing data")
        }
        let buffered = session.write(Data(bytes))
        return BridgeReplies.ok(request.id, ["buffered": buffered])
    }

    private func session(_ id: Int?) -> TCPSession? {
        guard let id else { return nil }
        lock.lock()
        let session = sessions[id]
        lock.unlock()
        return session
    }

    private func remove(_ id: Int) {
        lock.lock()
        sessions.removeValue(forKey: id)
        lock.unlock()
    }
}

private final class TCPSession: @unchecked Sendable {
    let id: Int
    private let connection: NWConnection
    private let emit: @Sendable ([String: String]) -> Void
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var outstanding = 0
    private var connected = false
    private var closed = false
    private var reading = false
    private var paused = false
    private var timeoutArmed = false
    private var localEnded = false
    private var remoteEnded = false

    init(id: Int, connection: NWConnection, emit: @escaping @Sendable ([String: String]) -> Void) {
        self.id = id
        self.connection = connection
        self.emit = emit
        queue = DispatchQueue(label: "linuxterminal.tcp.\(id)")
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            self?.handle(state)
        }
        connection.start(queue: queue)
    }

    func write(_ data: Data) -> Int {
        lock.lock()
        if closed {
            lock.unlock()
            return 0
        }
        outstanding += data.count
        let buffered = outstanding
        lock.unlock()
        if data.isEmpty { return buffered }
        connection.send(
            content: data,
            contentContext: .defaultMessage,
            isComplete: false,
            completion: .contentProcessed { [weak self] error in
                self?.finishedSend(byteCount: data.count, error: error)
            }
        )
        return buffered
    }

    func end() {
        lock.lock()
        if closed || localEnded {
            lock.unlock()
            return
        }
        localEnded = true
        let remoteDone = remoteEnded
        lock.unlock()
        connection.send(
            content: nil,
            contentContext: .defaultMessage,
            isComplete: true,
            completion: .contentProcessed { [weak self] error in
                guard let self else { return }
                if let error {
                    self.fail(self.describe(error), code: self.code(for: error))
                    return
                }
                if remoteDone { self.finishClean() }
            }
        )
    }

    func destroy() {
        lock.lock()
        if closed {
            lock.unlock()
            return
        }
        closed = true
        lock.unlock()
        connection.cancel()
    }

    func pause() {
        lock.lock()
        paused = true
        lock.unlock()
    }

    func resume() {
        lock.lock()
        paused = false
        let stopped = closed
        lock.unlock()
        if stopped == false { receive() }
    }

    private func handle(_ state: NWConnection.State) {
        switch state {
        case .ready:
            didConnect()
        case .waiting:
            armTimeout()
        case .failed(let error):
            fail(describe(error), code: code(for: error))
        case .cancelled:
            noteCancelled()
        default:
            break
        }
    }

    private func didConnect() {
        lock.lock()
        if connected || closed {
            lock.unlock()
            return
        }
        connected = true
        lock.unlock()
        emit(["kind": "net.connected", "conn": String(id)])
        receive()
    }

    private func armTimeout() {
        lock.lock()
        if timeoutArmed || connected || closed {
            lock.unlock()
            return
        }
        timeoutArmed = true
        lock.unlock()
        queue.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let done = self.connected || self.closed
            self.lock.unlock()
            if done == false {
                self.fail("timed out", code: "ETIMEDOUT")
            }
        }
    }

    private func receive() {
        lock.lock()
        if closed || paused || reading {
            lock.unlock()
            return
        }
        reading = true
        lock.unlock()
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            self.lock.lock()
            self.reading = false
            let stopped = self.closed
            let hold = self.paused
            self.lock.unlock()
            if stopped { return }
            if let data, data.isEmpty == false {
                self.emit(["kind": "net.data", "conn": String(self.id), "data": data.base64EncodedString()])
            }
            if let error {
                self.fail(self.describe(error), code: self.code(for: error))
                return
            }
            if isComplete {
                self.emit(["kind": "net.end", "conn": String(self.id)])
                self.lock.lock()
                self.remoteEnded = true
                let localDone = self.localEnded
                self.lock.unlock()
                if localDone { self.finishClean() }
                return
            }
            if hold == false { self.receive() }
        }
    }

    private func finishedSend(byteCount: Int, error: NWError?) {
        lock.lock()
        outstanding -= byteCount
        if outstanding < 0 { outstanding = 0 }
        let left = outstanding
        let stopped = closed
        lock.unlock()
        if let error {
            fail(describe(error), code: code(for: error))
            return
        }
        if stopped == false && left == 0 {
            emit(["kind": "net.drain", "conn": String(id)])
        }
    }

    private func finishClean() {
        lock.lock()
        if closed {
            lock.unlock()
            return
        }
        closed = true
        lock.unlock()
        emit(["kind": "net.close", "conn": String(id)])
        connection.cancel()
    }

    private func noteCancelled() {
        lock.lock()
        if closed {
            lock.unlock()
            return
        }
        closed = true
        lock.unlock()
        emit(["kind": "net.close", "conn": String(id), "error": "cancelled", "code": "ECONNRESET"])
    }

    private func fail(_ message: String, code: String) {
        lock.lock()
        if closed {
            lock.unlock()
            return
        }
        closed = true
        lock.unlock()
        emit(["kind": "net.close", "conn": String(id), "error": message, "code": code])
        connection.cancel()
    }

    private func describe(_ error: NWError) -> String {
        switch error {
        case .posix(let posix):
            return String(cString: strerror(posix.rawValue))
        case .dns(let dns):
            return "dns \(dns)"
        case .tls(let tls):
            return "tls \(tls)"
        default:
            return "connection failed"
        }
    }

    private func code(for error: NWError) -> String {
        switch error {
        case .posix(let posix):
            switch posix {
            case .ECONNREFUSED:
                return "ECONNREFUSED"
            case .ETIMEDOUT:
                return "ETIMEDOUT"
            case .EHOSTUNREACH, .ENETUNREACH:
                return "EHOSTUNREACH"
            case .ECONNRESET:
                return "ECONNRESET"
            default:
                return "ECONNRESET"
            }
        default:
            return "ECONNRESET"
        }
    }
}
