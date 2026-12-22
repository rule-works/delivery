public import JSON
public import JSON_Macros

extension Delivery.Account {
    @Coded
    public struct Signing: JSON.Coded, Swift.Hashable, Swift.Sendable {
        public let current: Delivery.Account.Signing.Key
        public let next: Delivery.Account.Signing.Key

        public init(current: Delivery.Account.Signing.Key, next: Delivery.Account.Signing.Key) {
            self.current = current
            self.next = next
        }
    }
}
