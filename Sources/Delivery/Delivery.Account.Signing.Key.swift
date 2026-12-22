public import JSON

extension Delivery.Account.Signing {
    public struct Key: Swift.Hashable, Swift.Sendable {
        public let text: Swift.String

        public init(_ text: Swift.String) {
            self.text = text
        }
    }
}

extension Delivery.Account.Signing.Key: JSON.Coded, Swift.RawRepresentable {
    public var rawValue: Swift.String { text }

    public init(rawValue: Swift.String) {
        self.init(rawValue)
    }
}
