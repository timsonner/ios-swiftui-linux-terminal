import XCTest
@testable import LinuxTerminalCore

final class BridgeMessageTests: XCTestCase {
    func testDecodesEachRequestOp() throws {
        let samples: [(String, String)] = [
            ("net.lookup", "{\"id\":1,\"op\":\"net.lookup\",\"name\":\"example.com\"}"),
            ("net.connect", "{\"id\":2,\"op\":\"net.connect\",\"conn\":4,\"host\":\"1.2.3.4\",\"port\":80,\"name\":\"example.com\"}"),
            ("net.write", "{\"id\":3,\"op\":\"net.write\",\"conn\":4,\"data\":\"YQ==\"}"),
            ("net.end", "{\"id\":4,\"op\":\"net.end\",\"conn\":4}"),
            ("net.destroy", "{\"id\":5,\"op\":\"net.destroy\",\"conn\":4}"),
            ("net.pause", "{\"id\":6,\"op\":\"net.pause\",\"conn\":4}"),
            ("net.resume", "{\"id\":7,\"op\":\"net.resume\",\"conn\":4}"),
            ("net.closeAll", "{\"id\":8,\"op\":\"net.closeAll\"}"),
            ("fs.getattr", "{\"id\":9,\"op\":\"fs.getattr\",\"path\":\"/a\"}"),
            ("fs.readdir", "{\"id\":10,\"op\":\"fs.readdir\",\"path\":\"/\"}"),
            ("fs.open", "{\"id\":11,\"op\":\"fs.open\",\"path\":\"/a\",\"flags\":{\"read\":true,\"write\":false,\"truncate\":false,\"append\":false}}"),
            ("fs.read", "{\"id\":12,\"op\":\"fs.read\",\"handle\":1,\"offset\":0,\"length\":8}"),
            ("fs.write", "{\"id\":13,\"op\":\"fs.write\",\"handle\":1,\"offset\":0,\"data\":\"YQ==\"}"),
            ("fs.truncate", "{\"id\":14,\"op\":\"fs.truncate\",\"handle\":1,\"size\":0}"),
            ("fs.fsync", "{\"id\":15,\"op\":\"fs.fsync\",\"handle\":1}"),
            ("fs.close", "{\"id\":16,\"op\":\"fs.close\",\"handle\":1}"),
            ("fs.create", "{\"id\":17,\"op\":\"fs.create\",\"path\":\"/a\",\"mode\":420}"),
            ("fs.mkdir", "{\"id\":18,\"op\":\"fs.mkdir\",\"path\":\"/d\",\"mode\":493}"),
            ("fs.remove", "{\"id\":19,\"op\":\"fs.remove\",\"path\":\"/a\",\"dir\":false}"),
            ("fs.rename", "{\"id\":20,\"op\":\"fs.rename\",\"from\":\"/a\",\"to\":\"/b\"}"),
            ("fs.setattr", "{\"id\":21,\"op\":\"fs.setattr\",\"path\":\"/a\",\"attr\":{\"mode\":420}}"),
            ("fs.symlink", "{\"id\":22,\"op\":\"fs.symlink\",\"path\":\"/b\",\"target\":\"a\"}"),
            ("fs.readlink", "{\"id\":23,\"op\":\"fs.readlink\",\"path\":\"/b\"}"),
            ("fs.link", "{\"id\":24,\"op\":\"fs.link\",\"target\":\"/a\",\"path\":\"/c\"}"),
            ("fs.statfs", "{\"id\":25,\"op\":\"fs.statfs\"}"),
            ("event", "{\"id\":26,\"op\":\"event\",\"kind\":\"state\",\"state\":\"ready\",\"detail\":\"\"}"),
        ]
        XCTAssertEqual(samples.map(\.0), BridgeOp.all)
        for (op, json) in samples {
            let request = try XCTUnwrap(BridgeCoding.request(from: Data(json.utf8)))
            XCTAssertEqual(request.op, op)
            XCTAssertGreaterThan(request.id, 0)
        }
        let opened = try XCTUnwrap(BridgeCoding.request(from: Data(samples[10].1.utf8)))
        XCTAssertEqual(opened.object("flags")?["read"]?.boolValue, true)
        XCTAssertEqual(opened.object("flags")?["write"]?.boolValue, false)
        let event = try XCTUnwrap(BridgeCoding.request(from: Data(samples[25].1.utf8)))
        XCTAssertEqual(TerminalEvent.parse(event), .state(.ready, detail: ""))
    }

    func testEncodesReplies() throws {
        let success = BridgeReply.success(id: 7, result: [
            "addresses": .array([.string("1.2.3.4")]),
        ])
        let successData = try XCTUnwrap(BridgeCoding.encode(success))
        let decodedSuccess = try XCTUnwrap(BridgeCoding.decodeReply(from: successData))
        XCTAssertEqual(decodedSuccess, success)

        let failure = BridgeReply.failure(id: 9, code: "ENOENT", message: "missing")
        let failureData = try XCTUnwrap(BridgeCoding.encode(failure))
        let decodedFailure = try XCTUnwrap(BridgeCoding.decodeReply(from: failureData))
        XCTAssertEqual(decodedFailure.ok, false)
        XCTAssertEqual(decodedFailure.code, "ENOENT")
        XCTAssertEqual(decodedFailure.message, "missing")
    }

    func testBase64RoundTrip() {
        let bytes = Array(UInt8.min...UInt8.max)
        let encoded = BridgeCoding.encodeBase64(bytes)
        XCTAssertEqual(BridgeCoding.decodeBase64(encoded), bytes)
    }

    func testUnknownOp() throws {
        let request = try XCTUnwrap(BridgeCoding.request(from: Data("{\"id\":3,\"op\":\"nope\"}".utf8)))
        let reply = try XCTUnwrap(BridgeOp.unknownReply(for: request))
        XCTAssertEqual(reply.ok, false)
        XCTAssertEqual(reply.code, "EINVAL")
        XCTAssertNil(BridgeOp.unknownReply(for: BridgeRequest(id: 1, op: "fs.getattr", fields: [:])))
    }
}
