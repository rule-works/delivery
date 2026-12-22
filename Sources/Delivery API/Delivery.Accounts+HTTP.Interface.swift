public import Delivery
public import HTTP
public import HTTP_Router
public import HTTP_Router_Interface
import HTTP_Router_JSON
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
                admitting: secret,
                otherwise: Delivery.Refusal.Reason(error: "unauthorized"),
                refusing: HTTP.Reply.JSON(Delivery.Refusal.Reason.coder),
                with: accounts
            )
        }
    }
}
