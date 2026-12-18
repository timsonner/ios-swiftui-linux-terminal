import Foundation
import LinuxTerminalCore

final class BridgeRouter: @unchecked Sendable {
    private let files: HostFileSystem
    private let network: NetworkBridge
    private let events: EventBox
    private let fileQueue = DispatchQueue(label: "linuxterminal.files")
    private let dnsQueue = DispatchQueue(label: "linuxterminal.dns")
    private let sinkLock = NSLock()
    private var sink: (@Sendable (TerminalEvent) -> Void)?

    init(root: URL) {
        let events = EventBox()
        files = HostFileSystem(root: root)
        network = NetworkBridge { event in
            events.send(event)
        }
        self.events = events
    }

    func setEmitter(_ emit: @escaping @Sendable ([String: String]) -> Void) {
        events.set(emit)
    }

    func setSink(_ sink: @escaping @Sendable (TerminalEvent) -> Void) {
        sinkLock.lock()
        self.sink = sink
        sinkLock.unlock()
    }

    func closeAll() {
        network.closeAll()
    }

    func handle(_ body: Any) async -> [String: Any] {
        guard let request = BridgeCoding.request(from: body) else {
            return BridgeReplies.fail(0, "EINVAL", "bad request")
        }
        if let unknown = BridgeOp.unknownReply(for: request) {
            return BridgeCoding.jsonObject(from: unknown)
        }
        if request.op == "event" {
            if let event = TerminalEvent.parse(request) {
                emit(event)
            }
            return BridgeReplies.ok(request.id, [:])
        }
        if request.op.hasPrefix("fs.") {
            return await withCheckedContinuation { continuation in
                fileQueue.async {
                    continuation.resume(returning: self.files.reply(to: request))
                }
            }
        }
        if request.op == "net.lookup" {
            return await withCheckedContinuation { continuation in
                dnsQueue.async {
                    continuation.resume(returning: self.lookup(request))
                }
            }
        }
        return network.reply(to: request)
    }

    private func lookup(_ request: BridgeRequest) -> [String: Any] {
        let name = request.string("name") ?? ""
        switch DNSResolver.lookupIPv4(name) {
        case .success(let addresses):
            return BridgeReplies.ok(request.id, ["addresses": addresses])
        case .failure(let failure):
            return BridgeReplies.fail(request.id, failure.code, failure.message)
        }
    }

    private func emit(_ event: TerminalEvent) {
        sinkLock.lock()
        let sink = self.sink
        sinkLock.unlock()
        sink?(event)
    }
}

enum BridgeReplies {
    static func ok(_ id: Int, _ result: [String: Any]) -> [String: Any] {
        ["id": id, "ok": true, "result": result]
    }

    static func fail(_ id: Int, _ code: String, _ message: String) -> [String: Any] {
        ["id": id, "ok": false, "code": code, "message": message]
    }
}

final class EventBox: @unchecked Sendable {
    private let lock = NSLock()
    private var emit: (@Sendable ([String: String]) -> Void)?

    func set(_ emit: @escaping @Sendable ([String: String]) -> Void) {
        lock.lock()
        self.emit = emit
        lock.unlock()
    }

    func send(_ event: [String: String]) {
        lock.lock()
        let emit = self.emit
        lock.unlock()
        emit?(event)
    }
}
