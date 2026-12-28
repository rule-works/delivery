public import Cardinal
public import JSON
public import JSON_Macros

extension Delivery.Account {
    @Coded
    public struct Closure: JSON.Coded, Swift.Hashable, Swift.Sendable {
        public let messages: Cardinal

        public init(messages: Cardinal) {
            self.messages = messages
        }
    }
}
