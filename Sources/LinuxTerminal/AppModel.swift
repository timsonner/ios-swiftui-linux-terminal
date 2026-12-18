import Foundation
import LinuxTerminalCore
import Observation
import SwiftUI

enum SessionPhase: Equatable {
    case booting
    case ready
    case unsupported(String)
    case failed(String)
    case exited(String)
}

@Observable
@MainActor
final class AppModel {
    var phase: SessionPhase = .booting
    var persistenceMessage = ""
    var ctrlLatched = false
    var fontSize: Int
    var screenTitle = "Linux Terminal"
    var bellCount = 0
    var showSettings = false
    private(set) var bridge: PageBridge?
    private var didStart = false
    private let fontKey = "terminalFontSize"

    init() {
        let stored = UserDefaults.standard.object(forKey: "terminalFontSize") as? Int
        fontSize = min(24, max(10, stored ?? 14))
        do {
            let folder = try SharedFolder.makeLinuxDirectory()
            bridge = PageBridge(folder: folder)
        } catch {
            bridge = nil
            phase = .failed("Could not open the shared folder")
        }
    }

    func start() {
        guard didStart == false else { return }
        didStart = true
        guard let bridge else { return }
        bridge.bind(self)
        bridge.reload(fontSize: fontSize, reset: false) { [weak self] message in
            self?.failIfBooting(message)
        }
    }

    func retry() {
        phase = .booting
        persistenceMessage = ""
        bridge?.reload(fontSize: fontSize, reset: false) { [weak self] message in
            self?.failIfBooting(message)
        }
    }

    func resetDataDisk() {
        phase = .booting
        persistenceMessage = ""
        bridge?.reload(fontSize: fontSize, reset: true) { [weak self] message in
            self?.failIfBooting(message)
        }
    }

    private func failIfBooting(_ message: String) {
        if case .booting = phase {
            phase = .failed(message)
        }
    }

    func sceneChanged(_ scene: ScenePhase) {
        if scene == .background || scene == .inactive {
            Task { await bridge?.sync() }
        }
    }

    func updateFontSize(_ value: Int) {
        let next = min(24, max(10, value))
        if fontSize != next { fontSize = next }
        UserDefaults.standard.set(next, forKey: fontKey)
        bridge?.setFontSize(next)
    }

    func toggleCtrl() {
        ctrlLatched.toggle()
        bridge?.setCtrlLatch(ctrlLatched)
    }

    func send(_ key: AccessoryKey) {
        bridge?.send(bytes: KeySequence.bytes(for: key))
        bridge?.focus()
    }

    func paste(_ text: String) {
        bridge?.paste(text)
        bridge?.focus()
    }

    func hideKeyboard() {
        bridge?.blur()
    }

    func apply(_ event: TerminalEvent) {
        switch event {
        case .state(let phase, let detail):
            switch phase {
            case .booting:
                self.phase = .booting
            case .ready:
                self.phase = .ready
                bridge?.setFontSize(fontSize)
            case .unsupported:
                self.phase = .unsupported(detail)
            case .failed:
                self.phase = .failed(detail.isEmpty ? "Linux failed to start" : detail)
            case .exited:
                self.phase = .exited(exitText(detail))
            case .persistenceUnavailable:
                persistenceMessage = detail.isEmpty ? "Changes will not be kept after closing" : detail
            }
        case .title(let title):
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            screenTitle = trimmed.isEmpty ? "Linux Terminal" : trimmed
        case .bell:
            bellCount += 1
        case .log:
            break
        case .ctrlLatch(let latched):
            ctrlLatched = latched
        }
    }

    private func exitText(_ detail: String) -> String {
        let lines = detail.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let kind = lines.first ?? "stopped"
        let code = lines.count > 1 ? lines[1] : ""
        let reason = lines.count > 2 ? lines[2] : ""
        var text = "Exit: " + kind
        if code.isEmpty == false { text += " (" + code + ")" }
        if reason.isEmpty == false { text += ". " + reason }
        return text
    }
}
