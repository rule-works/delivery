public import Byte
public import Cardinal
public import IETF_RFC_9110
public import Time

extension Delivery {
    public struct Message: Swift.Hashable, Swift.Sendable {
        public let id: Delivery.Message.ID
        public let destination: Delivery.Destination
        public let method: IETF.RFC.`9110`.Method
        public let headers: IETF.RFC.`9110`.Message.Headers
        public let body: [Byte]
        public let due: Time.Instant
        public let limit: Cardinal
        public let accepted: Time.Instant
        public let cancelled: Time.Instant?

        public init(
            id: Delivery.Message.ID,
            destination: Delivery.Destination,
            method: IETF.RFC.`9110`.Method,
            headers: IETF.RFC.`9110`.Message.Headers,
            body: [Byte],
            due: Time.Instant,
            limit: Cardinal,
            accepted: Time.Instant,
            cancelled: Time.Instant?
        ) {
            self.id = id
            self.destination = destination
            self.method = method
            self.headers = headers
            self.body = body
            self.due = due
            self.limit = limit
            self.accepted = accepted
            self.cancelled = cancelled
        }
    }
}
