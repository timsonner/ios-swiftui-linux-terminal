import Darwin
import Foundation

enum DNSResolver {
    struct Failure: Error {
        var code: String
        var message: String
    }

    static func lookupIPv4(_ name: String) -> Result<[String], Failure> {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.count > 253 || trimmed.contains("\0") || trimmed.contains("/") {
            return .failure(Failure(code: "EINVAL", message: "invalid name"))
        }
        var hints = addrinfo(
            ai_flags: AI_ADDRCONFIG,
            ai_family: AF_INET,
            ai_socktype: SOCK_STREAM,
            ai_protocol: IPPROTO_TCP,
            ai_addrlen: 0,
            ai_canonname: nil,
            ai_addr: nil,
            ai_next: nil
        )
        var info: UnsafeMutablePointer<addrinfo>?
        let code = getaddrinfo(trimmed, nil, &hints, &info)
        if code != 0 {
            let notFound = code == EAI_NONAME || code == EAI_FAIL
            let message = String(cString: gai_strerror(code))
            return .failure(Failure(code: notFound ? "ENOTFOUND" : "EIO", message: message))
        }
        defer {
            if let info {
                freeaddrinfo(info)
            }
        }
        var addresses: [String] = []
        var cursor = info
        while let node = cursor {
            if node.pointee.ai_family == AF_INET, let address = node.pointee.ai_addr {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let nameError = getnameinfo(
                    address,
                    node.pointee.ai_addrlen,
                    &host,
                    socklen_t(host.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                if nameError == 0 {
                    let text = String(cString: host)
                    if addresses.contains(text) == false && text.isEmpty == false {
                        addresses.append(text)
                    }
                }
            }
            cursor = node.pointee.ai_next
        }
        if addresses.isEmpty {
            return .failure(Failure(code: "ENOTFOUND", message: "no address"))
        }
        return .success(addresses)
    }
}
