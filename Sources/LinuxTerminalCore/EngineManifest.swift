import Foundation

public struct EngineFilePin: Equatable, Sendable {
    public let path: String
    public let sha256: String
    public let byteCount: Int

    public init(path: String, sha256: String, byteCount: Int) {
        self.path = path
        self.sha256 = sha256
        self.byteCount = byteCount
    }
}

public enum EngineManifest {
    public static let unkernelVersion = "0.3.0-261211-8c60aa6"
    public static let unkernelCommit = "8c60aa603a3e57e385b2abc7217702faf9a6cf81"
    public static let alpineVersion = "3.24.4"
    public static let xtermVersion = "6.0.0"
    public static let fitAddonVersion = "0.11.0"

    public static let files: [EngineFilePin] = [
        EngineFilePin(
            path: "Sources/LinuxTerminal/Resources/Engine/dist/web.mjs",
            sha256: "ccdec27a04d1ad6439ed2aafce2cef2943b85384b41242b6c2c3cb739185fc90",
            byteCount: 518984
        ),
        EngineFilePin(
            path: "Sources/LinuxTerminal/Resources/Engine/dist/_chunks/core.mjs",
            sha256: "89964df580cfd84757be69612c7d9d0d8b7f78fd8bafb1aaad91722821071c92",
            byteCount: 1108248
        ),
        EngineFilePin(
            path: "Sources/LinuxTerminal/Resources/Engine/dist/unkernel.wasm",
            sha256: "462be42ae29e3b0797dbb49fd55bf1a092d8b7f31c4dcd781c42038edd52d61b",
            byteCount: 13346400
        ),
        EngineFilePin(
            path: "Sources/LinuxTerminal/Resources/Engine/distros/alpine.erofs",
            sha256: "562fe5903b78ff621cb06ba89c16a07a62eb951fbbad3a2873975a09541c28bc",
            byteCount: 4046848
        ),
        EngineFilePin(
            path: "Sources/LinuxTerminal/Resources/Engine/xterm/xterm.mjs",
            sha256: "b336ec65a086c056d4804b3d4c2347da5663d3f23c3f25be866467bd8857ad59",
            byteCount: 344970
        ),
        EngineFilePin(
            path: "Sources/LinuxTerminal/Resources/Engine/xterm/xterm.css",
            sha256: "854a7c0fb70e8b1a083c16797ab827299fb18744f5ad34f227b48337e33293c6",
            byteCount: 7112
        ),
        EngineFilePin(
            path: "Sources/LinuxTerminal/Resources/Engine/xterm/addon-fit.mjs",
            sha256: "2d87e1bddc73be9111de8beee5370c3bb7aac9c94e18e6f245f02ca741ef1769",
            byteCount: 1967
        ),
    ]
}
