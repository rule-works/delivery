public import Byte
public import Cardinal
public import IETF_RFC_9110
import Product_Macro
public import Time

extension Delivery {
    @Memberwise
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
    }
}
