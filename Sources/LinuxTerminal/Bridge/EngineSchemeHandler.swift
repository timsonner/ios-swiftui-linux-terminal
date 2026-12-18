import Foundation
import WebKit

struct EngineSchemeHandler: URLSchemeHandler {
    func reply(for request: URLRequest) -> AsyncThrowingStream<URLSchemeTaskResult, Error> {
        AsyncThrowingStream { continuation in
            guard let file = EngineResources.file(for: request) else {
                continuation.finish(throwing: URLError(.fileDoesNotExist))
                return
            }
            do {
                let data = try Data(contentsOf: file.url)
                let responseURL = request.url ?? file.url
                let headers = [
                    "Content-Type": file.mime,
                    "Content-Length": String(data.count),
                    "Cache-Control": "no-store",
                ]
                guard let response = HTTPURLResponse(
                    url: responseURL,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: headers
                ) else {
                    continuation.finish(throwing: URLError(.badServerResponse))
                    return
                }
                continuation.yield(.response(response))
                continuation.yield(.data(data))
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
    }
}
