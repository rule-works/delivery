public import Delivery
import IETF_RFC_3986
import IETF_RFC_7519
public import IETF_RFC_9110
public import Time
public import Upstash
public import Upstash_QStash

extension Upstash.QStash.Signature {
    public static func headers(
        for leased: Delivery.Message.Leased,
        key: Upstash.QStash.Signature.Key,
        moment: Time.Instant
    ) -> IETF.RFC.`9110`.Message.Headers? {
        let message = leased.message
        let claims: IETF.RFC.`7519`.JWT.Claims
        do throws(IETF.RFC.`7519`.JWT.Claims.Error) {
            claims = try Upstash.QStash.Signature.claims(
                destination: message.destination.uri.value,
                body: message.body,
                moment: moment.seconds,
                id: "\(message.id.text).\(leased.number)"
            )
        } catch {
            return nil
        }
        guard let signature = Upstash.QStash.Signature(claims, key: key) else { return nil }
        return [
            IETF.RFC.`9110`.Field(name: Upstash.QStash.Header.signature, value: .init(unchecked: signature.token)),
            IETF.RFC.`9110`.Field(name: Upstash.QStash.Header.messageID, value: .init(unchecked: message.id.text)),
            IETF.RFC.`9110`.Field(name: Upstash.QStash.Header.retried, value: .init(unchecked: "\(leased.number.subtract.saturating(1))")),
        ]
    }
}

extension Upstash.QStash.Signature {
    public static func signing(
        over admission: Delivery.Admission,
        now: @escaping @Sendable () -> Time.Instant
    ) -> @Sendable (Delivery.Message.Leased) async -> IETF.RFC.`9110`.Message.Headers? {
        { leased in
            do throws(Delivery.Refusal) {
                let account = try await admission.account(owner: leased.owner)
                return headers(for: leased, key: .init(account.signing.current), moment: now())
            } catch {
                return nil
            }
        }
    }
}
