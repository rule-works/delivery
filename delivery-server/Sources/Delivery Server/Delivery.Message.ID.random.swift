import Byte
public import Delivery
import IETF_RFC_4648

extension Delivery.Message.ID {
    public static func random() -> Self {
        var generator = Swift.SystemRandomNumberGenerator()
        let bytes = [Byte].random(count: 18, using: &generator)
        return Self("msg_" + bytes.base64URL.encoded(padding: .omitted))
    }
}
