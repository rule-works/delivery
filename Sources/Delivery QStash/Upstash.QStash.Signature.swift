public import Delivery
import IETF_RFC_3986
import IETF_RFC_9110
public import Time
public import Upstash
public import Upstash_QStash

extension Upstash.QStash.Signature {
    public static func headers(
        for leased: Delivery.Message.Leased,
        key: Upstash.QStash.Signature.Key,
        moment: Time.Instant
    ) -> [Delivery.Header]? {
        let message = leased.message
        let claims = Upstash.QStash.Signature.Claims(
            destination: message.destination.uri.value,
            body: message.body,
            moment: moment.seconds,
            id: "\(message.id.text).\(leased.number)"
        )
        guard let signature = Upstash.QStash.Signature(claims, key: key) else { return nil }
        return [
            Delivery.Header(name: Upstash.QStash.Header.signature.description, value: signature.token),
            Delivery.Header(name: Upstash.QStash.Header.messageID.description, value: message.id.text),
            Delivery.Header(name: Upstash.QStash.Header.retried.description, value: "\(leased.number.subtract.saturating(1))"),
        ]
    }
}

extension Upstash.QStash.Signature {
    public static func signing(
        over admission: Delivery.Admission,
        now: @escaping @Sendable () -> Time.Instant
    ) -> @Sendable (Delivery.Message.Leased) async -> [Delivery.Header]? {
        { leased in
            do throws(Delivery.Refusal) {
                let account = try await admission.account(owner: leased.owner)
                return headers(for: leased, key: .init(rawValue: account.signing.current), moment: now())
            } catch {
                return nil
            }
        }
    }
}
