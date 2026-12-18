import Foundation

public enum BridgeValue: Equatable, Sendable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case object([String: BridgeValue])
    case array([BridgeValue])
    case null

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var intValue: Int? {
        if case .int(let value) = self { return value }
        return nil
    }

    public var doubleValue: Double? {
        switch self {
        case .double(let value):
            return value
        case .int(let value):
            return Double(value)
        default:
            return nil
        }
    }

    public var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    public var objectValue: [String: BridgeValue]? {
        if case .object(let value) = self { return value }
        return nil
    }
}

public struct BridgeRequest: Equatable, Sendable {
    public var id: Int
    public var op: String
    public var fields: [String: BridgeValue]

    public init(id: Int, op: String, fields: [String: BridgeValue]) {
        self.id = id
        self.op = op
        self.fields = fields
    }

    public func string(_ key: String) -> String? {
        fields[key]?.stringValue
    }

    public func int(_ key: String) -> Int? {
        fields[key]?.intValue
    }

    public func bool(_ key: String) -> Bool? {
        fields[key]?.boolValue
    }

    public func object(_ key: String) -> [String: BridgeValue]? {
        fields[key]?.objectValue
    }
}

public struct BridgeReply: Equatable, Sendable {
    public var id: Int
    public var ok: Bool
    public var result: [String: BridgeValue]
    public var code: String
    public var message: String

    public init(id: Int, ok: Bool, result: [String: BridgeValue], code: String, message: String) {
        self.id = id
        self.ok = ok
        self.result = result
        self.code = code
        self.message = message
    }

    public static func success(id: Int, result: [String: BridgeValue]) -> BridgeReply {
        BridgeReply(id: id, ok: true, result: result, code: "", message: "")
    }

    public static func failure(id: Int, code: String, message: String) -> BridgeReply {
        BridgeReply(id: id, ok: false, result: [:], code: code, message: message)
    }
}

public enum BridgeOp {
    public static let all: [String] = [
        "net.lookup",
        "net.connect",
        "net.write",
        "net.end",
        "net.destroy",
        "net.pause",
        "net.resume",
        "net.closeAll",
        "fs.getattr",
        "fs.readdir",
        "fs.open",
        "fs.read",
        "fs.write",
        "fs.truncate",
        "fs.fsync",
        "fs.close",
        "fs.create",
        "fs.mkdir",
        "fs.remove",
        "fs.rename",
        "fs.setattr",
        "fs.symlink",
        "fs.readlink",
        "fs.link",
        "fs.statfs",
        "event",
    ]

    public static func unknownReply(for request: BridgeRequest) -> BridgeReply? {
        if all.contains(request.op) {
            return nil
        }
        return .failure(id: request.id, code: "EINVAL", message: "unknown op")
    }
}
