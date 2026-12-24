public import Cardinal
import Product_Macro
public import Time

extension Delivery {
    @Memberwise
    public struct Attempt: Swift.Hashable, Swift.Sendable {
        public let message: Delivery.Message.ID
        public let number: Cardinal
        public let at: Time.Instant
        public let outcome: Delivery.Attempt.Outcome
        public let next: Time.Instant?
    }
}
