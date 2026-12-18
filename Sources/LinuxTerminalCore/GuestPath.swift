import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public enum GuestPath {
    public static func components(in raw: String) -> [String]? {
        guard let decoded = fullyDecoded(raw) else { return nil }
        return lexical(decoded, base: [])
    }

    public static func resolve(_ raw: String, within root: URL, followLast: Bool = true) -> URL? {
        let rootURL = root.standardizedFileURL
        guard let parts = components(in: raw) else { return nil }
        return walk(parts, root: rootURL, followLast: followLast)
    }

    public static func confinedSymlinkTarget(_ target: String, linkPath: String, within root: URL) -> String? {
        let rootURL = root.standardizedFileURL
        guard let linkParts = components(in: linkPath), linkParts.isEmpty == false else { return nil }
        let parent = Array(linkParts.dropLast())
        guard let expanded = expand(target, parent: parent, root: rootURL) else { return nil }
        return relativeString(from: parent, to: expanded)
    }

    private static func walk(_ parts: [String], root: URL, followLast: Bool) -> URL? {
        var current = parts
        var index = 0
        var hops = 0
        while index < current.count {
            let url = join(root, Array(current[0...index]))
            let isLast = index == current.count - 1
            if (isLast == false || followLast) && isSymbolicLink(url) {
                hops += 1
                if hops > 40 { return nil }
                guard let target = linkDestination(url) else { return nil }
                let parent = Array(current[0..<index])
                guard let replacement = expand(target, parent: parent, root: root) else { return nil }
                let rest = Array(current[(index + 1)...])
                current = replacement + rest
                index = 0
                continue
            }
            index += 1
        }
        let finalURL = join(root, current)
        guard isInside(finalURL, root: root) else { return nil }
        return finalURL
    }

    private static func expand(_ raw: String, parent: [String], root: URL) -> [String]? {
        guard let decoded = fullyDecoded(raw) else { return nil }
        let slashed = decoded.replacingOccurrences(of: "\\", with: "/")
        if slashed.hasPrefix("/") {
            let cleaned = URL(fileURLWithPath: slashed).standardizedFileURL
            guard isInside(cleaned, root: root) else { return nil }
            return relativeParts(from: root, to: cleaned)
        }
        return lexical(slashed, base: parent)
    }

    private static func fullyDecoded(_ raw: String) -> String? {
        if raw.contains("\0") { return nil }
        var text = raw
        for _ in 0..<4 {
            guard let next = text.removingPercentEncoding else { return nil }
            if next == text { break }
            text = next
        }
        if text.contains("\0") { return nil }
        let lower = text.lowercased()
        if lower.contains("%00") || lower.contains("%2e") || lower.contains("%2f") || lower.contains("%5c") {
            return nil
        }
        return text
    }

    private static func lexical(_ text: String, base: [String]) -> [String]? {
        let slashed = text.replacingOccurrences(of: "\\", with: "/")
        if slashed.contains("\0") { return nil }
        var out = base
        for piece in slashed.split(separator: "/", omittingEmptySubsequences: true) {
            let name = String(piece)
            if name == "." { continue }
            if name == ".." {
                if out.isEmpty { return nil }
                out.removeLast()
                continue
            }
            out.append(name)
        }
        return out
    }

    private static func relativeParts(from root: URL, to url: URL) -> [String]? {
        let rootPath = root.path
        let path = url.path
        if path == rootPath { return [] }
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        guard path.hasPrefix(prefix) else { return nil }
        let suffix = path.dropFirst(prefix.count)
        return suffix.split(separator: "/").map(String.init)
    }

    private static func relativeString(from parent: [String], to target: [String]) -> String {
        var shared = 0
        while shared < parent.count && shared < target.count && parent[shared] == target[shared] {
            shared += 1
        }
        var parts: [String] = []
        if shared < parent.count {
            for _ in shared..<parent.count {
                parts.append("..")
            }
        }
        if shared < target.count {
            parts.append(contentsOf: target[shared...])
        }
        if parts.isEmpty { return "." }
        return parts.joined(separator: "/")
    }

    private static func join(_ root: URL, _ parts: [String]) -> URL {
        var url = root
        for part in parts {
            url = url.appendingPathComponent(part)
        }
        return url
    }

    private static func isInside(_ url: URL, root: URL) -> Bool {
        let rootPath = root.path
        let path = url.standardizedFileURL.path
        if path == rootPath { return true }
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        return path.hasPrefix(prefix)
    }

    private static func isSymbolicLink(_ url: URL) -> Bool {
        var info = stat()
        if lstat(url.path, &info) != 0 { return false }
        return (info.st_mode & S_IFMT) == S_IFLNK
    }

    private static func linkDestination(_ url: URL) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)
        let count = readlink(url.path, &buffer, buffer.count - 1)
        if count < 0 { return nil }
        let bytes = buffer.prefix(Int(count)).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }
}
