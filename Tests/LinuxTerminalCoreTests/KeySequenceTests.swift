import XCTest
@testable import LinuxTerminalCore

final class KeySequenceTests: XCTestCase {
    func testAccessoryKeys() {
        XCTAssertEqual(KeySequence.bytes(for: .escape), [0x1B])
        XCTAssertEqual(KeySequence.bytes(for: .tab), [0x09])
        XCTAssertEqual(KeySequence.bytes(for: .controlC), [0x03])
        XCTAssertEqual(KeySequence.bytes(for: .arrowUp), [0x1B, 0x5B, 0x41])
        XCTAssertEqual(KeySequence.bytes(for: .arrowDown), [0x1B, 0x5B, 0x42])
        XCTAssertEqual(KeySequence.bytes(for: .arrowRight), [0x1B, 0x5B, 0x43])
        XCTAssertEqual(KeySequence.bytes(for: .arrowLeft), [0x1B, 0x5B, 0x44])
        XCTAssertEqual(KeySequence.bytes(for: .home), [0x1B, 0x5B, 0x48])
        XCTAssertEqual(KeySequence.bytes(for: .end), [0x1B, 0x5B, 0x46])
        XCTAssertEqual(KeySequence.bytes(for: .pipe), [0x7C])
        XCTAssertEqual(KeySequence.bytes(for: .slash), [0x2F])
        XCTAssertEqual(KeySequence.bytes(for: .dash), [0x2D])
    }

    func testControlMapping() {
        XCTAssertEqual(KeySequence.applyingControl(to: "a"), [0x01])
        XCTAssertEqual(KeySequence.applyingControl(to: "z"), [0x1A])
        XCTAssertEqual(KeySequence.applyingControl(to: "A"), [0x01])
        XCTAssertEqual(KeySequence.applyingControl(to: "["), [0x1B])
        XCTAssertEqual(KeySequence.applyingControl(to: "1"), [0x31])
        XCTAssertEqual(KeySequence.applyingControl(to: " "), [0x20])
        XCTAssertEqual(KeySequence.applyingControl(to: "/"), [0x2F])
        XCTAssertEqual(KeySequence.applyingControl(to: "ab"), Array("ab".utf8))
    }
}
