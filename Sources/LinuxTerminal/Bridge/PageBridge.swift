import Foundation
import LinuxTerminalCore
import WebKit

@MainActor
final class PageBridge {
    let page: WebPage
    private let handler: BridgeMessageHandler
    private let router: BridgeRouter
    private let pump: EventPump
    private let schemeReady: Bool
    private var loadGeneration = 0

    init(folder: URL) {
        let router = BridgeRouter(root: folder)
        let pump = EventPump()
        router.setEmitter { event in
            pump.enqueue(event)
        }
        let handler = BridgeMessageHandler(router: router)
        var configuration = WebPage.Configuration()
        configuration.websiteDataStore = .default()
        let controller = WKUserContentController()
        controller.addScriptMessageHandlerWithReply(handler, contentWorld: .page, name: "linuxterm")
        configuration.userContentController = controller
        var ready = false
        if let scheme = URLScheme("linuxterm") {
            configuration.urlSchemeHandlers[scheme] = EngineSchemeHandler()
            ready = true
        }
        page = WebPage(configuration: configuration)
        self.handler = handler
        self.router = router
        self.pump = pump
        schemeReady = ready
        pump.deliver = { [weak self] events in
            Task { @MainActor in
                await self?.deliver(events)
            }
        }
    }

    func bind(_ model: AppModel) {
        router.setSink { [weak model] event in
            Task { @MainActor in
                model?.apply(event)
            }
        }
    }

    func reload(fontSize: Int, reset: Bool, onFailure: @escaping (String) -> Void) {
        router.closeAll()
        load(fontSize: fontSize, reset: reset, onFailure: onFailure)
    }

    func send(bytes: [UInt8]) {
        let encoded = BridgeCoding.encodeBase64(bytes)
        Task {
            await call(
                "window.linuxterm.sendBytesBase64(bytes); return true;",
                arguments: ["bytes": encoded]
            )
        }
    }

    func focus() {
        Task {
            await call("window.linuxterm.focus(); return true;")
        }
    }

    func blur() {
        Task {
            await call("window.linuxterm.blur(); return true;")
        }
    }

    func paste(_ text: String) {
        Task {
            await call(
                "window.linuxterm.paste(text); return true;",
                arguments: ["text": text]
            )
        }
    }

    func setFontSize(_ size: Int) {
        Task {
            await call(
                "window.linuxterm.setFontSize(size); return true;",
                arguments: ["size": size]
            )
        }
    }

    func setCtrlLatch(_ on: Bool) {
        Task {
            await call(
                "window.linuxterm.setCtrlLatch(on); return true;",
                arguments: ["on": on]
            )
        }
    }

    func sync() async {
        await call("const value = await window.linuxterm.sync(); return value;")
    }

    private func load(fontSize: Int, reset: Bool, onFailure: @escaping (String) -> Void) {
        guard schemeReady else {
            onFailure("Could not register the linuxterm scheme")
            return
        }
        var components = URLComponents()
        components.scheme = "linuxterm"
        components.host = "app"
        components.path = "/index.html"
        var items = [URLQueryItem(name: "font", value: String(fontSize))]
        if reset {
            items.append(URLQueryItem(name: "reset", value: "1"))
        }
        components.queryItems = items
        guard let url = components.url else {
            onFailure("Could not open the terminal page")
            return
        }
        loadGeneration += 1
        let generation = loadGeneration
        let request = URLRequest(url: url)
        Task { @MainActor in
            do {
                for try await _ in self.page.load(request) {
                }
            } catch {
                guard generation == self.loadGeneration else { return }
                onFailure("Linux failed to start")
            }
        }
    }

    private func deliver(_ events: [[String: String]]) async {
        await call(
            "window.linuxtermBridge.deliver(events); return true;",
            arguments: ["events": events]
        )
    }

    private func call(_ body: String, arguments: [String: Any] = [:]) async {
        do {
            _ = try await page.callJavaScript(body, arguments: arguments, in: nil, contentWorld: .page)
        } catch {
            return
        }
    }
}

final class EventPump: @unchecked Sendable {
    var deliver: (@Sendable ([[String: String]]) -> Void)?
    private let lock = NSLock()
    private var queue: [[String: String]] = []
    private var scheduled = false

    func enqueue(_ event: [String: String]) {
        lock.lock()
        queue.append(event)
        let shouldSchedule = scheduled == false
        if shouldSchedule { scheduled = true }
        lock.unlock()
        if shouldSchedule {
            DispatchQueue.main.async { [weak self] in
                self?.flush()
            }
        }
    }

    private func flush() {
        lock.lock()
        let batch = queue
        queue = []
        scheduled = false
        let deliver = self.deliver
        lock.unlock()
        if batch.isEmpty == false {
            deliver?(batch)
        }
    }
}
