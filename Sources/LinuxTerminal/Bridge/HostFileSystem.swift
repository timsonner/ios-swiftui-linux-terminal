import Darwin
import Foundation
import LinuxTerminalCore

final class HostFileSystem: @unchecked Sendable {
    private let root: URL
    private let lock = NSLock()
    private var files: [Int: OpenFile] = [:]
    private var nextHandle = 1

    init(root: URL) {
        self.root = root
    }

    func reply(to request: BridgeRequest) -> [String: Any] {
        do {
            let result = try perform(request)
            return BridgeReplies.ok(request.id, result)
        } catch let error as HostError {
            return BridgeReplies.fail(request.id, error.code, error.message)
        } catch {
            return BridgeReplies.fail(request.id, "EIO", "file error")
        }
    }

    private func perform(_ request: BridgeRequest) throws -> [String: Any] {
        switch request.op {
        case "fs.getattr":
            let url = try located(request, followLast: true)
            let info = try status(url, follow: false)
            return ["attr": attributes(info)]
        case "fs.readdir":
            let url = try located(request, followLast: true)
            let info = try status(url, follow: false)
            if (info.st_mode & S_IFMT) != S_IFDIR {
                throw HostError(code: "ENOTDIR", message: "not a directory")
            }
            return ["entries": try list(url)]
        case "fs.open":
            return try openFile(request, create: false)
        case "fs.create":
            return try openFile(request, create: true)
        case "fs.mkdir":
            let url = try located(request, followLast: false)
            try rejectRoot(url)
            let mode = unixMode(request.int("mode") ?? 0o755)
            let rc = url.path.withCString { Darwin.mkdir($0, mode) }
            if rc != 0 { throw hostError() }
            let chmodRc = url.path.withCString { Darwin.chmod($0, mode) }
            if chmodRc != 0 { throw hostError() }
            return [:]
        case "fs.remove":
            let url = try located(request, followLast: false)
            try rejectRoot(url)
            let info = try status(url, follow: false)
            let isDir = (info.st_mode & S_IFMT) == S_IFDIR
            let wantsDir = request.bool("dir") ?? false
            if wantsDir && isDir == false {
                throw HostError(code: "ENOTDIR", message: "not a directory")
            }
            if wantsDir == false && isDir {
                throw HostError(code: "EISDIR", message: "is a directory")
            }
            let rc = url.path.withCString { wantsDir ? Darwin.rmdir($0) : Darwin.unlink($0) }
            if rc != 0 { throw hostError() }
            return [:]
        case "fs.rename":
            guard let from = request.string("from"), let to = request.string("to") else {
                throw HostError(code: "EINVAL", message: "missing path")
            }
            let source = try place(from, followLast: false)
            let dest = try place(to, followLast: false)
            try rejectRoot(source)
            try rejectRoot(dest)
            let rc = source.path.withCString { sourcePointer in
                dest.path.withCString { destPointer in
                    Darwin.rename(sourcePointer, destPointer)
                }
            }
            if rc != 0 { throw hostError() }
            return [:]
        case "fs.setattr":
            let url = try located(request, followLast: true)
            guard let attr = request.object("attr") else {
                throw HostError(code: "EINVAL", message: "missing attributes")
            }
            if let mode = attr["mode"]?.intValue {
                let bits = unixMode(mode)
                let rc = url.path.withCString { Darwin.chmod($0, bits) }
                if rc != 0 { throw hostError() }
            }
            if let size = attr["size"]?.intValue {
                if size < 0 { throw HostError(code: "EINVAL", message: "bad size") }
                let rc = url.path.withCString { Darwin.truncate($0, off_t(size)) }
                if rc != 0 { throw hostError() }
            }
            if let mtime = attr["mtimeMs"]?.intValue {
                let atime = attr["atimeMs"]?.intValue ?? mtime
                try setTimes(url, access: atime, modify: mtime)
            }
            return [:]
        case "fs.symlink":
            guard let path = request.string("path"), let target = request.string("target") else {
                throw HostError(code: "EINVAL", message: "missing path")
            }
            guard let stored = GuestPath.confinedSymlinkTarget(target, linkPath: path, within: root) else {
                throw HostError(code: "EPERM", message: "symlink escapes the shared folder")
            }
            let url = try place(path, followLast: false)
            try rejectRoot(url)
            let rc = stored.withCString { targetPointer in
                url.path.withCString { pathPointer in
                    Darwin.symlink(targetPointer, pathPointer)
                }
            }
            if rc != 0 { throw hostError() }
            return [:]
        case "fs.readlink":
            let url = try located(request, followLast: false)
            return ["target": try readLink(url)]
        case "fs.link":
            guard let target = request.string("target"), let path = request.string("path") else {
                throw HostError(code: "EINVAL", message: "missing path")
            }
            let existing = try place(target, followLast: true)
            let created = try place(path, followLast: false)
            try rejectRoot(created)
            let rc = existing.path.withCString { targetPointer in
                created.path.withCString { pathPointer in
                    Darwin.link(targetPointer, pathPointer)
                }
            }
            if rc != 0 { throw hostError() }
            return [:]
        case "fs.statfs":
            return try volume()
        case "fs.read":
            return ["data": try readHandle(request).base64EncodedString()]
        case "fs.write":
            return ["written": try writeHandle(request)]
        case "fs.truncate":
            try truncateHandle(request)
            return [:]
        case "fs.fsync":
            let file = try openFile(request.int("handle") ?? -1)
            if Darwin.fsync(file.fd) != 0 { throw hostError() }
            return [:]
        case "fs.close":
            try closeHandle(request.int("handle") ?? -1)
            return [:]
        default:
            throw HostError(code: "EINVAL", message: "unknown file op")
        }
    }

    private func openFile(_ request: BridgeRequest, create: Bool) throws -> [String: Any] {
        let followLast = create == false
        let url = try located(request, followLast: followLast)
        if create { try rejectRoot(url) }
        let flags = OpenFlags(request.object("flags"))
        var bits: Int32 = O_CLOEXEC
        if create {
            bits |= O_CREAT | O_EXCL | O_RDWR
        } else if flags.read && flags.write {
            bits |= O_RDWR
        } else if flags.write {
            bits |= O_WRONLY
        } else {
            bits |= O_RDONLY
        }
        if create == false && flags.truncate { bits |= O_TRUNC }
        let mode = unixMode(request.int("mode") ?? 0o644)
        let fd = url.path.withCString { Darwin.open($0, bits, mode) }
        if fd < 0 { throw hostError() }
        if create {
            if Darwin.fchmod(fd, mode) != 0 {
                let error = hostError()
                Darwin.close(fd)
                throw error
            }
        }
        let info: stat
        do {
            info = try fstat(fd)
        } catch {
            Darwin.close(fd)
            throw error
        }
        if (info.st_mode & S_IFMT) == S_IFDIR {
            Darwin.close(fd)
            throw HostError(code: "EISDIR", message: "is a directory")
        }
        let handle = store(OpenFile(fd: fd, append: flags.append))
        return ["handle": handle, "attr": attributes(info)]
    }

    private func readHandle(_ request: BridgeRequest) throws -> Data {
        let file = try openFile(request.int("handle") ?? -1)
        let offset = request.int("offset") ?? 0
        let length = request.int("length") ?? 0
        if offset < 0 || length < 0 { throw HostError(code: "EINVAL", message: "bad range") }
        let capped = min(length, 256 * 1024)
        if capped == 0 { return Data() }
        var data = Data(count: capped)
        var filled = 0
        var position = off_t(offset)
        while filled < capped {
            let remaining = capped - filled
            let count: ssize_t = data.withUnsafeMutableBytes { buffer in
                guard let base = buffer.baseAddress else { return -1 }
                return Darwin.pread(file.fd, base.advanced(by: filled), remaining, position)
            }
            if count < 0 { throw hostError() }
            if count == 0 { break }
            filled += Int(count)
            position += off_t(count)
        }
        return data.prefix(filled)
    }

    private func writeHandle(_ request: BridgeRequest) throws -> Int {
        let file = try openFile(request.int("handle") ?? -1)
        guard let text = request.string("data"), let bytes = BridgeCoding.decodeBase64(text) else {
            throw HostError(code: "EINVAL", message: "missing data")
        }
        if bytes.isEmpty { return 0 }
        let offset: Int
        if file.append {
            let info = try fstat(file.fd)
            offset = Int(exactly: info.st_size) ?? 0
        } else {
            offset = request.int("offset") ?? 0
        }
        if offset < 0 { throw HostError(code: "EINVAL", message: "bad range") }
        let data = Data(bytes)
        var sent = 0
        var position = off_t(offset)
        while sent < data.count {
            let count: ssize_t = data.withUnsafeBytes { buffer in
                guard let base = buffer.baseAddress else { return -1 }
                return Darwin.pwrite(file.fd, base.advanced(by: sent), data.count - sent, position)
            }
            if count < 0 { throw hostError() }
            if count == 0 { break }
            sent += Int(count)
            position += off_t(count)
        }
        return sent
    }

    private func truncateHandle(_ request: BridgeRequest) throws {
        let file = try openFile(request.int("handle") ?? -1)
        let size = request.int("size") ?? -1
        if size < 0 { throw HostError(code: "EINVAL", message: "bad size") }
        if Darwin.ftruncate(file.fd, off_t(size)) != 0 { throw hostError() }
    }

    private func closeHandle(_ handle: Int) throws {
        let file = try take(handle)
        file.close()
    }

    private func located(_ request: BridgeRequest, followLast: Bool) throws -> URL {
        guard let path = request.string("path") else {
            throw HostError(code: "EINVAL", message: "missing path")
        }
        return try place(path, followLast: followLast)
    }

    private func place(_ path: String, followLast: Bool) throws -> URL {
        guard let url = GuestPath.resolve(path, within: root, followLast: followLast) else {
            throw HostError(code: "EACCES", message: "path escapes the shared folder")
        }
        return url
    }

    private func rejectRoot(_ url: URL) throws {
        if url.standardizedFileURL.path == root.standardizedFileURL.path {
            throw HostError(code: "EPERM", message: "cannot change the shared folder root")
        }
    }

    private func list(_ url: URL) throws -> [[String: Any]] {
        guard let dir = url.path.withCString({ Darwin.opendir($0) }) else { throw hostError() }
        defer { Darwin.closedir(dir) }
        var entries: [[String: Any]] = []
        while true {
            errno = 0
            guard let item = Darwin.readdir(dir) else {
                if errno != 0 { throw hostError() }
                break
            }
            let name = entryName(item)
            if name.isEmpty || name == "." || name == ".." || name.contains("/") { continue }
            let child = url.appendingPathComponent(name)
            let info = try status(child, follow: false)
            entries.append(["name": name, "type": kind(info)])
        }
        return entries
    }

    private func entryName(_ entry: UnsafeMutablePointer<dirent>) -> String {
        var name = entry.pointee.d_name
        return withUnsafePointer(to: &name) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: MemoryLayout.size(ofValue: name)) {
                String(cString: $0)
            }
        }
    }

    private func readLink(_ url: URL) throws -> String {
        var buffer = [CChar](repeating: 0, count: 4096)
        let count = url.path.withCString { Darwin.readlink($0, &buffer, buffer.count - 1) }
        if count < 0 { throw hostError() }
        let length = Int(count)
        if length < 0 || length >= buffer.count {
            throw HostError(code: "EIO", message: "symlink too long")
        }
        buffer[length] = 0
        return String(cString: buffer)
    }

    private func volume() throws -> [String: Any] {
        var stats = statvfs()
        let rc = root.path.withCString { Darwin.statvfs($0, &stats) }
        if rc != 0 { throw hostError() }
        return [
            "bsize": wide(stats.f_bsize),
            "blocks": wide(stats.f_blocks),
            "bfree": wide(stats.f_bfree),
            "bavail": wide(stats.f_bavail),
            "files": wide(stats.f_files),
            "ffree": wide(stats.f_ffree),
            "namelen": wide(stats.f_namemax),
        ]
    }

    private func setTimes(_ url: URL, access: Int, modify: Int) throws {
        if access < 0 || modify < 0 { throw HostError(code: "EINVAL", message: "bad time") }
        let times = [stamp(access), stamp(modify)]
        let rc: Int32 = times.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return -1 }
            return url.path.withCString { Darwin.utimensat(AT_FDCWD, $0, base, 0) }
        }
        if rc != 0 { throw hostError() }
    }

    private func stamp(_ milliseconds: Int) -> timespec {
        let seconds = time_t(milliseconds / 1000)
        let nanos = (milliseconds % 1000) * 1_000_000
        return timespec(tv_sec: seconds, tv_nsec: nanos)
    }

    private func status(_ url: URL, follow: Bool) throws -> stat {
        var info = stat()
        let rc = url.path.withCString { pointer in
            follow ? Darwin.stat(pointer, &info) : Darwin.lstat(pointer, &info)
        }
        if rc != 0 { throw hostError() }
        return info
    }

    private func fstat(_ fd: Int32) throws -> stat {
        var info = stat()
        if Darwin.fstat(fd, &info) != 0 { throw hostError() }
        return info
    }

    private func attributes(_ info: stat) -> [String: Any] {
        [
            "type": kind(info),
            "mode": Int(info.st_mode & mode_t(0o777)),
            "size": Int(exactly: info.st_size) ?? 0,
            "mtimeMs": milliseconds(info.st_mtimespec),
            "ctimeMs": milliseconds(info.st_ctimespec),
            "atimeMs": milliseconds(info.st_atimespec),
        ]
    }

    private func kind(_ info: stat) -> String {
        switch info.st_mode & S_IFMT {
        case S_IFDIR:
            return "dir"
        case S_IFLNK:
            return "symlink"
        default:
            return "file"
        }
    }

    private func milliseconds(_ value: timespec) -> Int {
        let seconds = Int64(value.tv_sec) * 1000
        let extra = Int64(value.tv_nsec) / 1_000_000
        return Int(exactly: seconds + extra) ?? 0
    }

    private func unixMode(_ mode: Int) -> mode_t {
        mode_t(mode & 0o777)
    }

    private func wide<T: BinaryInteger>(_ value: T) -> Int {
        Int(exactly: value) ?? 0
    }

    private func store(_ file: OpenFile) -> Int {
        lock.lock()
        let handle = nextHandle
        nextHandle += 1
        files[handle] = file
        lock.unlock()
        return handle
    }

    private func openFile(_ handle: Int) throws -> OpenFile {
        lock.lock()
        let file = files[handle]
        lock.unlock()
        guard let file else { throw HostError(code: "EBADF", message: "bad handle") }
        return file
    }

    private func take(_ handle: Int) throws -> OpenFile {
        lock.lock()
        let file = files.removeValue(forKey: handle)
        lock.unlock()
        guard let file else { throw HostError(code: "EBADF", message: "bad handle") }
        return file
    }

    private func hostError() -> HostError {
        let code = errno
        let message = String(cString: strerror(code))
        return HostError(code: errnoName(code), message: message)
    }

    private func errnoName(_ code: Int32) -> String {
        switch code {
        case ENOENT:
            return "ENOENT"
        case EEXIST:
            return "EEXIST"
        case ENOTDIR:
            return "ENOTDIR"
        case EISDIR:
            return "EISDIR"
        case ENOTEMPTY:
            return "ENOTEMPTY"
        case EACCES:
            return "EACCES"
        case EPERM:
            return "EPERM"
        case EINVAL:
            return "EINVAL"
        case EIO:
            return "EIO"
        case EROFS:
            return "EROFS"
        case ENOSPC:
            return "ENOSPC"
        case EBUSY:
            return "EBUSY"
        case EBADF:
            return "EBADF"
        default:
            return "EIO"
        }
    }
}

private struct HostError: Error {
    var code: String
    var message: String
}

private struct OpenFlags {
    var read: Bool
    var write: Bool
    var truncate: Bool
    var append: Bool

    init(_ object: [String: BridgeValue]?) {
        read = object?["read"]?.boolValue ?? false
        write = object?["write"]?.boolValue ?? false
        truncate = object?["truncate"]?.boolValue ?? false
        append = object?["append"]?.boolValue ?? false
    }
}

private final class OpenFile {
    let fd: Int32
    let append: Bool
    private var open = true

    init(fd: Int32, append: Bool) {
        self.fd = fd
        self.append = append
    }

    func close() {
        if open {
            Darwin.close(fd)
            open = false
        }
    }

    deinit {
        close()
    }
}
