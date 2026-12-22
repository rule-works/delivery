public import Delivery
public import HTTP
public import HTTP_Router
public import HTTP_Router_Interface
import HTTP_Router_JSON
import IETF_RFC_6750
public import IETF_RFC_9110
public import Secret

extension Delivery.Accounts: HTTP.Interface {}

extension Delivery.Accounts {
    public static func answer(
        over accounts: Delivery.Accounts,
        secret: Secret.Token
    ) -> @Sendable (HTTP.Router.Request) async -> HTTP.Router.Response {
        { request in
            await HTTP.answer(
                request,
                admitting: { (bearer: IETF.RFC.`6750`.Bearer?) async throws(Delivery.Refusal.Reason) in
                    guard let bearer, !secret.text.isEmpty, Secret.Token(bearer.token) == secret else { throw .init(error: "unauthorized") }
                },
                refusing: HTTP.Reply.JSON(Delivery.Refusal.Reason.coder),
                with: { (_: Swift.Void) in accounts }
            )
        }
    }
}
