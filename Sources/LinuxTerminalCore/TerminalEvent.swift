import Foundation

public enum BootPhase: String, Equatable, Sendable {
    case booting
    case ready
    case unsupported
    case failed
    case exited
    case persistenceUnavailable
}

public enum TerminalEvent: Equatable, Sendable {
    case state(BootPhase, detail: String)
    case title(String)
    case bell
    case log(String)
    case ctrlLatch(Bool)

    public static func parse(_ request: BridgeRequest) -> TerminalEvent? {
        guard request.op == "event" else { return nil }
        let kind = request.string("kind") ?? ""
        switch kind {
        case "state":
            let name = request.string("state") ?? ""
            guard let phase = BootPhase(rawValue: name) else { return nil }
            return .state(phase, detail: request.string("detail") ?? "")
        case "title":
            return .title(request.string("title") ?? "")
        case "bell":
            return .bell
        case "log":
            return .log(request.string("message") ?? "")
        case "ctrlLatch":
            let detail = request.string("detail") ?? ""
            if let flag = request.bool("latched") {
                return .ctrlLatch(flag)
            }
            return .ctrlLatch(detail == "true")
        default:
            return nil
        }
    }
}
