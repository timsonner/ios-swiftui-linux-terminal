import Foundation

struct EngineFile {
    var url: URL
    var mime: String
}

enum EngineResources {
    static func file(for request: URLRequest) -> EngineFile? {
        guard let url = request.url else { return nil }
        if url.absoluteString.lowercased().contains("%00") { return nil }
        let relative = safeRelativePath(url.path)
        guard let relative else { return nil }
        guard let root = Bundle.module.resourceURL?.appendingPathComponent("Engine") else { return nil }
        let file = root.appendingPathComponent(relative)
        let rootPath = root.standardizedFileURL.path
        let filePath = file.standardizedFileURL.path
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        guard filePath == rootPath || filePath.hasPrefix(prefix) else { return nil }
        guard FileManager.default.fileExists(atPath: filePath) else { return nil }
        return EngineFile(url: file, mime: mimeType(for: relative))
    }

    static func mimeType(for path: String) -> String {
        let lower = path.lowercased()
        if lower.hasSuffix(".html") { return "text/html" }
        if lower.hasSuffix(".js") || lower.hasSuffix(".mjs") { return "text/javascript" }
        if lower.hasSuffix(".css") { return "text/css" }
        if lower.hasSuffix(".wasm") { return "application/wasm" }
        return "application/octet-stream"
    }

    private static func safeRelativePath(_ path: String) -> String? {
        if path.contains("\0") || path.contains("\\") { return nil }
        let pieces = path.split(separator: "/", omittingEmptySubsequences: true)
        var parts: [String] = []
        for piece in pieces {
            let name = String(piece)
            if name == "." { continue }
            if name == ".." { return nil }
            if name.contains(":") { return nil }
            parts.append(name)
        }
        if parts.isEmpty { return nil }
        return parts.joined(separator: "/")
    }
}
