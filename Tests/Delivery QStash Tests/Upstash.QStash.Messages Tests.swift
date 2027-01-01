import Delivery
import Delivery_QStash
import Interface
import Interface_Test_Support
import Standard_Library_Extensions_Test_Support
import Testing
import Time
import Upstash
import Upstash_QStash

@Suite(.hang)
struct `Upstash.QStash.Messages Tests` {
    static let unavailable = Delivery.Messages(
        publish: { _ throws(Delivery.Refusal) in throw .unavailable },
        message: { _ throws(Delivery.Refusal) in throw .notFound },
        cancel: { _ throws(Delivery.Refusal) in throw .notFound },
        failed: { _ throws(Delivery.Refusal) in throw .unavailable },
        resend: { _ throws(Delivery.Refusal) in throw .unavailable }
    )

    static func served(_ messages: Delivery.Messages) -> Upstash.QStash.Messages {
        Upstash.QStash.Messages(over: messages, now: { Time.Instant(secondsSinceUnixEpoch: 0) })
    }

    @Test
    func `get asks the messages for the one message`() async {
        #expect(
            await Interface.Laws.traces(
                Self.served,
                Upstash.QStash.Messages.Get.self,
                .init(id: "one"),
                at: .root,
                on: Self.unavailable,
                as: [.message(id: .init("one"))]
            )
        )
    }

    @Test
    func `cancel asks the messages to cancel the one message`() async {
        #expect(
            await Interface.Laws.traces(
                Self.served,
                Upstash.QStash.Messages.Cancel.self,
                .init(id: "one"),
                at: .root,
                on: Self.unavailable,
                as: [.cancel(id: .init("one"))]
            )
        )
    }
}
