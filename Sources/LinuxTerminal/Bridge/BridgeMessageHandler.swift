import Foundation
import WebKit

@MainActor
final class BridgeMessageHandler: NSObject, WKScriptMessageHandlerWithReply {
    private let router: BridgeRouter

    init(router: BridgeRouter) {
        self.router = router
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) async -> (Any?, String?) {
        let reply = await router.handle(message.body)
        return (reply, nil)
    }
}
