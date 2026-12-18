import Foundation
import XCTest
@testable import LinuxTerminalCore

final class EngineManifestTests: XCTestCase {
    func testPinsMatchChecksumFile() throws {
        let root = repositoryRoot()
        let checksums = try loadChecksums(root)
        XCTAssertFalse(EngineManifest.files.isEmpty)
        XCTAssertEqual(EngineManifest.unkernelVersion, "0.3.0-261211-8c60aa6")
        XCTAssertEqual(EngineManifest.unkernelCommit, "8c60aa603a3e57e385b2abc7217702faf9a6cf81")
        XCTAssertEqual(EngineManifest.alpineVersion, "3.24.4")
        XCTAssertEqual(EngineManifest.xtermVersion, "6.0.0")
        XCTAssertEqual(EngineManifest.fitAddonVersion, "0.11.0")
        for pin in EngineManifest.files {
            XCTAssertEqual(checksums[pin.path], pin.sha256, pin.path)
            let file = root.appendingPathComponent(pin.path)
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            XCTAssertEqual(byteCount(attributes[.size]), pin.byteCount, pin.path)
        }
    }

    private func loadChecksums(_ root: URL) throws -> [String: String] {
        let url = root.appendingPathComponent("Vendor").appendingPathComponent("SHA256SUMS")
        let text = try String(contentsOf: url, encoding: .utf8)
        var map: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard let space = trimmed.firstIndex(of: " ") else { continue }
            let hash = String(trimmed[..<space])
            let path = trimmed[trimmed.index(after: space)...].trimmingCharacters(in: .whitespaces)
            map[String(path)] = hash
        }
        return map
    }

    private func byteCount(_ value: Any?) -> Int? {
        if let number = value as? NSNumber {
            return number.intValue
        }
        if let int = value as? Int {
            return int
        }
        if let int = value as? UInt64 {
            return Int(exactly: int)
        }
        return nil
    }

    private func repositoryRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
