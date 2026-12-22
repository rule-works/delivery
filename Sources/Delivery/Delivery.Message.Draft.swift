public import Byte
public import Cardinal
public import IETF_RFC_9110
public import Time

extension Delivery.Message {
    public struct Draft: Swift.Hashable, Swift.Sendable {
        public let destination: Delivery.Destination
        public let method: IETF.RFC.`9110`.Method
        public let headers: IETF.RFC.`9110`.Message.Headers
        public let body: [Byte]
        public let due: Time.Instant?
        public let limit: Cardinal

        public init(
            destination: Delivery.Destination,
            method: IETF.RFC.`9110`.Method = .post,
            headers: IETF.RFC.`9110`.Message.Headers = [],
            body: [Byte] = [],
            due: Time.Instant? = nil,
            limit: Cardinal = Delivery.Message.Draft.limit
        ) {
            self.destination = destination
            self.method = method
            self.headers = headers
            self.body = body
            self.due = due
            self.limit = limit
        }
    }
}

extension Delivery.Message.Draft {
    public static let limit: Cardinal = 4
}
