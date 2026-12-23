public import Delivery
public import Time

extension Delivery.Messages {
    public struct Context: Sendable {
        let owner: Delivery.Owner
        let now: @Sendable () -> Time.Instant
        let name: @Sendable () throws(Delivery.Refusal) -> Delivery.Message.ID
    }
}
