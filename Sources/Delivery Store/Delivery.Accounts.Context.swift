public import Delivery
public import Secret
public import Time

extension Delivery.Accounts {
    public struct Context: Sendable {
        let now: @Sendable () -> Time.Instant
        let secret: @Sendable () throws(Delivery.Refusal) -> Secret.Token
    }
}
