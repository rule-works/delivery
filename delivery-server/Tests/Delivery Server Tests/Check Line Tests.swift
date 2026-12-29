import Byte
import Delivery
import Delivery_Server
import Delivery_Server_Check
import IETF_RFC_9110
import Testing

@Suite struct `Delivery.Server.Check.Line Tests` {
    @Test func `the line holds the message id, the signature and the body in lowercase hexadecimal`() {
        let request = IETF.RFC.`9110`.Message.Request<[Byte]>(
            method: .post,
            target: .asterisk,
            headers: [
                .init(name: .init(unchecked: "Upstash-Signature"), value: .init(unchecked: "signed")),
                .init(name: .init(unchecked: "upstash-message-id"), value: .init(unchecked: "msg_1")),
            ],
            content: [Swift.UInt8]([0x00, 0x0F, 0xA0, 0xFF]).map { Byte(bitPattern: $0) }
        )
        #expect(Delivery.Server.Check.Line(request: request).description == "delivery msg_1 signed 000fa0ff")
    }

    @Test func `the line writes a dash for a field the request does not have, and nothing for no body`() {
        let request = IETF.RFC.`9110`.Message.Request<[Byte]>(method: .post, target: .asterisk)
        #expect(Delivery.Server.Check.Line(request: request).description == "delivery - - ")
    }
}
