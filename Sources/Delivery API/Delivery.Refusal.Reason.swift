public import Delivery
public import JSON
public import JSON_Macros

extension Delivery.Refusal {
    @Coded
    public struct Reason: JSON.Coded, Swift.Error, Swift.Hashable, Swift.Sendable {
        public let error: Swift.String

        public init(error: Swift.String) {
            self.error = error
        }
    }
}
