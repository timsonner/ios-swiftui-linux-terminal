import Foundation
import XCTest
@testable import LinuxTerminalCore

final class GuestPathTests: XCTestCase {
    func testLexicalPaths() {
        XCTAssertEqual(GuestPath.components(in: ""), [])
        XCTAssertEqual(GuestPath.components(in: "/"), [])
        XCTAssertEqual(GuestPath.components(in: "a/../b"), ["b"])
        XCTAssertEqual(GuestPath.components(in: "a/./b"), ["a", "b"])
        XCTAssertNil(GuestPath.components(in: "../etc"))
        XCTAssertNil(GuestPath.components(in: "%2e%2e/etc"))
        XCTAssertNil(GuestPath.components(in: "%2e%2e%2fetc"))
        XCTAssertNil(GuestPath.components(in: "%252e%252e/etc"))
        XCTAssertNil(GuestPath.components(in: "..%2fetc"))
        XCTAssertEqual(GuestPath.components(in: "dir/%2e%2e/file"), ["file"])
        XCTAssertNil(GuestPath.components(in: "a\\..\\..\\etc"))
    }

    func testValidNestedPaths() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let nested = root.appendingPathComponent("a").appendingPathComponent("b")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let file = nested.appendingPathComponent("c")
        try Data("hi".utf8).write(to: file)
        let resolved = GuestPath.resolve("a/./b/c", within: root)
        XCTAssertEqual(resolved?.standardizedFileURL.path, file.standardizedFileURL.path)
        XCTAssertEqual(GuestPath.resolve("", within: root)?.standardizedFileURL.path, root.standardizedFileURL.path)
        XCTAssertEqual(GuestPath.resolve("/", within: root)?.standardizedFileURL.path, root.standardizedFileURL.path)
        XCTAssertNil(GuestPath.resolve("../etc", within: root))
    }

    func testSymlinkEscapeIsRejected() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let outside = root.deletingLastPathComponent().appendingPathComponent(root.lastPathComponent + "-out")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: outside) }
        let secret = outside.appendingPathComponent("secret")
        try Data("no".utf8).write(to: secret)
        let link = root.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: secret.path)
        XCTAssertNil(GuestPath.resolve("link", within: root))
        XCTAssertNil(GuestPath.resolve("link/extra", within: root))

        let nested = root.appendingPathComponent("nested")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let relative = nested.appendingPathComponent("rel")
        try FileManager.default.createSymbolicLink(
            atPath: relative.path,
            withDestinationPath: "../../" + outside.lastPathComponent + "/secret"
        )
        XCTAssertNil(GuestPath.resolve("nested/rel", within: root))
    }

    func testSymlinkInsideRootIsAccepted() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("hello.txt")
        try Data("hi".utf8).write(to: file)
        let link = root.appendingPathComponent("alias")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "hello.txt")
        let resolved = GuestPath.resolve("alias", within: root)
        XCTAssertEqual(resolved?.lastPathComponent, "hello.txt")
        let stored = GuestPath.confinedSymlinkTarget("hello.txt", linkPath: "alias", within: root)
        XCTAssertEqual(stored, "hello.txt")
        XCTAssertNil(GuestPath.confinedSymlinkTarget("../secret", linkPath: "alias", within: root))
    }

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
}
