public import Byte
public import Cardinal
public import IETF_RFC_9110
import Product_Macro
public import Time

extension Delivery.Message {
    @Memberwise
    public struct Draft: Swift.Hashable, Swift.Sendable {
        public let destination: Delivery.Destination
        @Default(IETF.RFC.`9110`.Method.post)
        public let method: IETF.RFC.`9110`.Method
        @Default([])
        public let headers: IETF.RFC.`9110`.Message.Headers
        @Default([])
        public let body: [Byte]
        @Default(nil)
        public let due: Time.Instant?
        @Default(Delivery.Message.Draft.limit)
        public let limit: Cardinal
    }
}

extension Delivery.Message.Draft {
    public static let limit: Cardinal = 4
}
