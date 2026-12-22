import Byte
public import Delivery
import IETF_RFC_4648

extension Delivery.Message.ID {
    public static func random() -> Self {
        let bytes = (0..<18).map { _ in Byte(bitPattern: Swift.UInt8.random(in: .min ... .max)) }
        return Self("msg_" + bytes.base64URL.encoded(padding: .omitted))
    }
}
