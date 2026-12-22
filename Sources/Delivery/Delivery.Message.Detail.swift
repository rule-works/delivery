extension Delivery.Message {
    public struct Detail: Swift.Hashable, Swift.Sendable {
        public let message: Delivery.Message
        public let attempts: [Delivery.Attempt]
        public let standing: Delivery.Message.Standing

        public init(message: Delivery.Message, attempts: [Delivery.Attempt]) {
            self.message = message
            self.attempts = attempts
            self.standing = Delivery.Message.Standing(of: message, after: attempts)
        }
    }
}
