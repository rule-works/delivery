import Cardinal
import Delivery
import Delivery_Dispatch
import IETF_RFC_9110
import Interface
import Interface_Test_Support
import Standard_Library_Extensions_Test_Support
import Synchronization
import Testing
import Time

@Suite(.hang)
struct `Delivery.Dispatch Tests` {
    static let moment = Time.Instant(secondsSinceUnixEpoch: 0)

    static func leased(_ id: String) throws -> Delivery.Message.Leased {
        Delivery.Message.Leased(
            message: Delivery.Message(
                id: .init(id),
                destination: try Delivery.Destination("https://example.com/hook"),
                method: .post,
                headers: [],
                body: [],
                due: moment,
                limit: Cardinal(3 as UInt),
                accepted: moment,
                cancelled: nil
            ),
            owner: .init("a"),
            number: Cardinal(1 as UInt)
        )
    }

    @Test
    func `a pass leases once, then sends and records each leased message in order`() async throws {
        let first = try Self.leased("first")
        let second = try Self.leased("second")
        let queue = Delivery.Queue(
            lease: { _ in [first, second] },
            record: { input in
                Delivery.Attempt(message: input.message, number: input.number, at: Self.moment, outcome: input.outcome, next: nil)
            },
            purge: { _ in 0 }
        )
        let sender = Delivery.Sender(send: { input in input.leased == first ? .answered(status: 200) : .unreachable })
        // SAFETY: a Mutex, not an actor: it guards only short appends and reads of this record, none across an await; no atomic holds a collection.
        let steps = Mutex<[Delivery.Dispatch.Base.Call]>([])
        let dispatch = Delivery.Dispatch(
            queue: Delivery.Queue(answering: Interface.Recorded(queue) { call in steps.withLock { $0.append(.queue(call)) } }),
            sender: Delivery.Sender(answering: Interface.Recorded(sender) { call in steps.withLock { $0.append(.sender(call)) } })
        )

        let attempts = try await dispatch.pass(limit: Cardinal(2 as UInt))

        let root = Interface.Path<Delivery.Queue, Delivery.Queue>.root
        let wire = Interface.Path<Delivery.Sender, Delivery.Sender>.root
        #expect(attempts.map(\.outcome) == [.answered(status: 200), .unreachable])
        #expect(
            steps.withLock { $0 } == [
                .queue(root.call(Delivery.Queue.Lease.self, .init(limit: Cardinal(2 as UInt)))),
                .sender(wire.call(Delivery.Sender.Send.self, .init(leased: first))),
                .queue(
                    root.call(
                        Delivery.Queue.Record.self,
                        .init(message: first.message.id, number: first.number, outcome: .answered(status: 200))
                    )
                ),
                .sender(wire.call(Delivery.Sender.Send.self, .init(leased: second))),
                .queue(
                    root.call(
                        Delivery.Queue.Record.self,
                        .init(message: second.message.id, number: second.number, outcome: .unreachable)
                    )
                ),
            ]
        )
    }

    @Test
    func `a pass that cannot lease sends nothing`() async {
        let queue = Delivery.Queue(
            lease: { _ throws(Delivery.Refusal) in throw .unavailable },
            record: { _ throws(Delivery.Refusal) in throw .unavailable },
            purge: { _ throws(Delivery.Refusal) in throw .unavailable }
        )
        let sender = Delivery.Sender(send: { _ in .unreachable })
        // SAFETY: a Mutex, not an actor: it guards only short appends and reads of this record, none across an await; no atomic holds a collection.
        let steps = Mutex<[Delivery.Dispatch.Base.Call]>([])
        let dispatch = Delivery.Dispatch(
            queue: Delivery.Queue(answering: Interface.Recorded(queue) { call in steps.withLock { $0.append(.queue(call)) } }),
            sender: Delivery.Sender(answering: Interface.Recorded(sender) { call in steps.withLock { $0.append(.sender(call)) } })
        )

        await #expect(throws: Delivery.Refusal.unavailable) { try await dispatch.pass(limit: Cardinal(2 as UInt)) }
        #expect(
            steps.withLock { $0 } == [
                .queue(Interface.Path<Delivery.Queue, Delivery.Queue>.root.call(Delivery.Queue.Lease.self, .init(limit: Cardinal(2 as UInt))))
            ]
        )
    }

    @Test
    func `a pass is a program that names each call of the queue and the sender, in order`() async throws {
        let first = try Self.leased("first")
        let base = Delivery.Dispatch.Base(
            queue: Delivery.Queue(
                lease: { _ in [first] },
                record: { input in
                    Delivery.Attempt(message: input.message, number: input.number, at: Self.moment, outcome: input.outcome, next: nil)
                },
                purge: { _ in 0 }
            ),
            sender: Delivery.Sender(send: { _ in .answered(status: 200) })
        )
        var trace: [Delivery.Dispatch.Base.Call] = []

        let attempts = try await Delivery.Dispatch.program(limit: Cardinal(1 as UInt)).run(on: base) { trace.append($0) }

        #expect(attempts.map(\.outcome) == [.answered(status: 200)])
        #expect(
            trace == [
                .queue(.lease(limit: Cardinal(1 as UInt))),
                .sender(.send(leased: first)),
                .queue(.record(message: first.message.id, number: first.number, outcome: .answered(status: 200))),
            ]
        )
    }
}
