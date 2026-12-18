import Foundation

public enum AccessoryKey: Equatable, Sendable {
    case escape
    case tab
    case controlC
    case arrowLeft
    case arrowDown
    case arrowUp
    case arrowRight
    case pipe
    case slash
    case dash
    case home
    case end
}

public enum KeySequence {
    public static func bytes(for key: AccessoryKey) -> [UInt8] {
        switch key {
        case .escape:
            return [0x1B]
        case .tab:
            return [0x09]
        case .controlC:
            return [0x03]
        case .arrowUp:
            return [0x1B, 0x5B, 0x41]
        case .arrowDown:
            return [0x1B, 0x5B, 0x42]
        case .arrowRight:
            return [0x1B, 0x5B, 0x43]
        case .arrowLeft:
            return [0x1B, 0x5B, 0x44]
        case .home:
            return [0x1B, 0x5B, 0x48]
        case .end:
            return [0x1B, 0x5B, 0x46]
        case .pipe:
            return [0x7C]
        case .slash:
            return [0x2F]
        case .dash:
            return [0x2D]
        }
    }

    public static func applyingControl(to text: String) -> [UInt8] {
        let scalars = Array(text.unicodeScalars)
        guard scalars.count == 1, let scalar = scalars.first else {
            return Array(text.utf8)
        }
        let value = scalar.value
        if value >= 97 && value <= 122 {
            return [UInt8(value - 96)]
        }
        if value >= 64 && value <= 95 {
            return [UInt8(value - 64)]
        }
        return Array(text.utf8)
    }
}
