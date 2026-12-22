public import Delivery
public import HTTP
public import HTTP_Router
import HTTP_Router_Interface
import IETF_RFC_6750
public import IETF_RFC_9110
import Secret
public import Time
public import Upstash
public import Upstash_QStash

extension Upstash.QStash.API {
    public init(over messages: Delivery.Messages, keys: Upstash.QStash.Signature.Keys, now: @escaping @Sendable () -> Time.Instant) {
        self.init(messages: Upstash.QStash.Messages(over: messages, now: now), keys: Upstash.QStash.Keys(get: { _ throws(Upstash.QStash.Failure) in keys }))
    }
}

extension Upstash.QStash.API {
    public static func answer(
        over admission: Delivery.Admission,
        messages: @escaping @Sendable (Delivery.Owner) -> Delivery.Messages,
        now: @escaping @Sendable () -> Time.Instant
    ) -> @Sendable (HTTP.Router.Request) async -> HTTP.Router.Response {
        { request in
            await HTTP.answer(
                request,
                admitting: { (bearer: IETF.RFC.`6750`.Bearer?) async throws(Upstash.QStash.Failure) -> Delivery.Account in
                    let unauthorized = Upstash.QStash.Failure.refused(Upstash.QStash.Error(error: "unauthorized"), .unauthorized)
                    guard let bearer else { throw unauthorized }
                    do throws(Delivery.Refusal) {
                        return try await admission.holder(token: Secret.Token(bearer.token))
                    } catch {
                        throw error == .notFound ? unauthorized : Upstash.QStash.Failure(error)
                    }
                },
                refusing: Upstash.QStash.Failure.Refusal(),
                with: { (account: Delivery.Account) in
                    Upstash.QStash.API(
                        over: messages(account.owner),
                        keys: Upstash.QStash.Signature.Keys(current: .init(rawValue: account.signing.current), next: .init(rawValue: account.signing.next)),
                        now: now
                    )
                }
            )
        }
    }
}
