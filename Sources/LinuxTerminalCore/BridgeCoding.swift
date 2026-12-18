import CoreFoundation
import Foundation

public enum BridgeCoding {
    public static func encodeBase64(_ bytes: [UInt8]) -> String {
        Data(bytes).base64EncodedString()
    }

    public static func decodeBase64(_ text: String) -> [UInt8]? {
        guard let data = Data(base64Encoded: text) else { return nil }
        return [UInt8](data)
    }

    public static func request(from body: Any) -> BridgeRequest? {
        let object: [String: Any]
        if let dictionary = body as? [String: Any] {
            object = dictionary
        } else if let dictionary = body as? NSDictionary {
            var converted: [String: Any] = [:]
            for (key, value) in dictionary {
                guard let name = key as? String else { continue }
                converted[name] = value
            }
            object = converted
        } else {
            return nil
        }
        return makeRequest(object)
    }

    public static func request(from data: Data) -> BridgeRequest? {
        guard let body = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return request(from: body)
    }

    public static func encode(_ reply: BridgeReply) -> Data? {
        try? JSONSerialization.data(withJSONObject: jsonObject(from: reply))
    }

    public static func decodeReply(from data: Data) -> BridgeReply? {
        guard let body = try? JSONSerialization.jsonObject(with: data) else { return nil }
        guard let object = body as? [String: Any] else { return nil }
        let id = intValue(object["id"]) ?? 0
        let ok = boolValue(object["ok"]) ?? false
        let code = object["code"] as? String ?? ""
        let message = object["message"] as? String ?? ""
        let result = object["result"].map { bridgeValue(from: $0).objectValue ?? [:] } ?? [:]
        return BridgeReply(id: id, ok: ok, result: result, code: code, message: message)
    }

    public static func jsonObject(from reply: BridgeReply) -> [String: Any] {
        var object: [String: Any] = [
            "id": reply.id,
            "ok": reply.ok,
        ]
        if reply.ok {
            object["result"] = foundationObject(from: .object(reply.result))
        } else {
            object["code"] = reply.code
            object["message"] = reply.message
        }
        return object
    }

    private static func makeRequest(_ object: [String: Any]) -> BridgeRequest {
        let id = intValue(object["id"]) ?? 0
        let op = object["op"] as? String ?? ""
        var fields: [String: BridgeValue] = [:]
        for (key, value) in object where key != "id" && key != "op" {
            fields[key] = bridgeValue(from: value)
        }
        return BridgeRequest(id: id, op: op, fields: fields)
    }

    public static func bridgeValue(from value: Any) -> BridgeValue {
        if value is NSNull {
            return .null
        }
        if let text = value as? String {
            return .string(text)
        }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return .bool(number.boolValue)
            }
            let magnitude = number.doubleValue
            if magnitude.isFinite, let int = Int(exactly: magnitude) {
                return .int(int)
            }
            return .double(magnitude)
        }
        if let dictionary = value as? [String: Any] {
            var object: [String: BridgeValue] = [:]
            for (key, item) in dictionary {
                object[key] = bridgeValue(from: item)
            }
            return .object(object)
        }
        if let dictionary = value as? NSDictionary {
            var object: [String: BridgeValue] = [:]
            for (key, item) in dictionary {
                guard let name = key as? String else { continue }
                object[name] = bridgeValue(from: item)
            }
            return .object(object)
        }
        if let list = value as? [Any] {
            return .array(list.map { bridgeValue(from: $0) })
        }
        return .null
    }

    private static func foundationObject(from value: BridgeValue) -> Any {
        switch value {
        case .string(let text):
            return text
        case .int(let int):
            return int
        case .double(let double):
            return double
        case .bool(let flag):
            return flag
        case .object(let object):
            var dictionary: [String: Any] = [:]
            for (key, item) in object {
                dictionary[key] = foundationObject(from: item)
            }
            return dictionary
        case .array(let array):
            return array.map { foundationObject(from: $0) }
        case .null:
            return NSNull()
        }
    }

    private static func intValue(_ value: Any?) -> Int? {
        guard let value else { return nil }
        if let int = value as? Int { return int }
        if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
            return Int(exactly: number.doubleValue)
        }
        return nil
    }

    private static func boolValue(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber else { return nil }
        if CFGetTypeID(number) == CFBooleanGetTypeID() {
            return number.boolValue
        }
        return nil
    }
}
