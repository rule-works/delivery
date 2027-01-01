import Cardinal
import Clock_Concurrency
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

    static func leased(_ id: String, to destination: String = "https://example.com/hook") throws -> Delivery.Message.Leased {
        Delivery.Message.Leased(
            message: Delivery.Message(
                id: .init(id),
                destination: try Delivery.Destination(destination),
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
    func `a message is sent by one process while its lease lasts`() throws {
        let stage = Stage(try (1...4).map { try Self.leased("m\($0)") })
        func pass(_ process: String) {
            let dispatch = Delivery.Dispatch(queue: stage.queue, sender: stage.sender(process) { _ in .seconds(25) })
            stage.start { do throws(Delivery.Refusal) { _ = try await dispatch.pass(limit: 16) } catch {} }
        }
        pass("one")
        stage.advance(seconds: 61)
        pass("two")
        stage.advance(seconds: 120)
        #expect(stage.sent.map(\.message).sorted() == ["m1", "m2", "m3", "m4"])
        #expect(stage.sent.allSatisfy { $0.process == "one" })
    }

    @Test
    func `a slow destination delays only its own messages`() throws {
        let stage = Stage([try Self.leased("slow", to: "https://slow.example.com/hook"), try Self.leased("other")])
        let sender = stage.sender("one") { $0.id.text == "slow" ? .seconds(30) : .zero }
        let dispatch = Delivery.Dispatch(queue: stage.queue, sender: sender)
        stage.start { do throws(Delivery.Refusal) { _ = try await dispatch.pass(limit: 16) } catch {} }
        stage.advance(seconds: 60)
        #expect(stage.sent.first { $0.message == "other" }?.second == 0)
    }

    @Test
    func `two workers on one queue send each message once`() throws {
        let stage = Stage(try (1...40).map { try Self.leased("m\($0)", to: "https://host\($0 % 8).example.com/hook") })
        for process in ["one", "two"] {
            let base = Delivery.Dispatch.Base(queue: stage.queue, sender: stage.sender(process) { _ in .seconds(25) })
            stage.start { await base.work(every: .seconds(1), on: stage.clock) }
        }
        stage.advance(seconds: 300)
        #expect(stage.sent.count == 40)
        #expect(Set(stage.sent.map(\.message)).count == 40)
    }

    @Test
    func `a slow destination with a backlog leaves room for the others`() throws {
        let slow = try (1...100).map { try Self.leased("slow\($0)", to: "https://slow.example.com/hook/\($0)") }
        let stage = Stage(slow + [try Self.leased("other")])
        let sender = stage.sender("one") { $0.id.text == "other" ? .zero : .seconds(30) }
        let base = Delivery.Dispatch.Base(queue: stage.queue, sender: sender)
        stage.start { await base.work(every: .seconds(1), on: stage.clock) }
        #expect(stage.sent.contains { $0.message == "other" })
        #expect(stage.sent.count == 5)
        stage.advance(seconds: 1_000)
        #expect(stage.sent.count == 101)
        #expect(Set(stage.sent.map(\.message)).count == 101)
    }

    @Test
    func `more messages than a worker sends at once are all sent, as soon as others end`() throws {
        let stage = Stage(try (1...200).map { try Self.leased("m\($0)", to: "https://host\($0).example.com/hook") })
        let base = Delivery.Dispatch.Base(queue: stage.queue, sender: stage.sender("one") { _ in .seconds(10) })
        stage.start { await base.work(every: .seconds(1), on: stage.clock) }
        #expect(stage.sent.count == 64)
        stage.advance(seconds: 30)
        #expect(stage.sent.count == 200)
    }

    @Test
    func `a send that does not end is cut off and recorded before its lease ends`() throws {
        let stage = Stage([try Self.leased("first")])
        let base = Delivery.Dispatch.Base(queue: stage.queue, sender: stage.sender("one") { _ in .seconds(3_600) })
        stage.start { await base.work(every: .seconds(1), on: stage.clock) }
        stage.advance(seconds: 44)
        #expect(stage.outcome(of: "first") == nil)
        stage.advance(seconds: 1)
        #expect(stage.outcome(of: "first") == .unreachable)
    }

    @Test
    func `a message whose lease came too late to send is left to the next lease`() async throws {
        let first = try Self.leased("first")
        let clock = Clock.Test()
        let dispatch = Delivery.Dispatch(
            queue: Delivery.Queue(
                lease: { _ in
                    await clock.advance(by: .seconds(50))
                    return [first]
                },
                record: { _ throws(Delivery.Refusal) in throw .notFound },
                purge: { _ in 0 }
            ),
            sender: Delivery.Sender(send: { _ in
                Issue.record("the message was sent")
                return .unreachable
            }),
            on: clock
        )
        await #expect(throws: Delivery.Refusal.unavailable) { try await dispatch.pass(limit: 1) }
    }

    @Test
    func `a worker that is stopped ends, and records no failure for a send it cut off`() throws {
        let stage = Stage([try Self.leased("first")])
        let base = Delivery.Dispatch.Base(queue: stage.queue, sender: stage.sender("one") { _ in .seconds(30) })
        let worker = stage.start { await base.work(every: .seconds(1), on: stage.clock) }
        worker.cancel()
        stage.start {}
        #expect(stage.sent.count == 1)
        #expect(stage.outcome(of: "first") == nil)
    }

    @Test
    func `a pass leases once, and sends and records every message, also where another's record is refused`() async throws {
        let first = try Self.leased("first")
        let second = try Self.leased("second")
        let queue = Delivery.Queue(
            lease: { _ in [first, second] },
            record: { input throws(Delivery.Refusal) in
                guard input.message == second.message.id else { throw .notFound }
                return Delivery.Attempt(message: input.message, number: input.number, at: Self.moment, outcome: input.outcome, next: nil)
            },
            purge: { _ in 0 }
        )
        let sender = Delivery.Sender(send: { _ in .answered(status: 200) })
        // SAFETY: a Mutex, not an actor: it guards only short appends and reads of this record, none across an await; no atomic holds a collection.
        let steps = Mutex<[Delivery.Dispatch.Base.Call]>([])
        let dispatch = Delivery.Dispatch(
            queue: Delivery.Queue(answering: Interface.Recorded(queue) { call in steps.withLock { $0.append(.queue(call)) } }),
            sender: Delivery.Sender(answering: Interface.Recorded(sender) { call in steps.withLock { $0.append(.sender(call)) } })
        )

        await #expect(throws: Delivery.Refusal.notFound) { try await dispatch.pass(limit: Cardinal(2 as UInt)) }

        let made = steps.withLock { $0 }
        #expect(made.count == 5)
        #expect(made.first == .queue(.lease(limit: Cardinal(2 as UInt), excluding: [])))
        for leased in [first, second] {
            let sent = made.firstIndex(of: .sender(.send(leased: leased)))
            let recorded = made.firstIndex(of: .queue(.record(message: leased.message.id, number: leased.number, outcome: .answered(status: 200))))
            #expect(try #require(sent) < #require(recorded))
        }
    }

    @Test
    func `a pass gives its attempts in the order the messages were leased`() async throws {
        let leased = try (1...4).map { try Self.leased("m\($0)") }
        let queue = Delivery.Queue(
            lease: { _ in leased },
            record: { input in Delivery.Attempt(message: input.message, number: input.number, at: Self.moment, outcome: input.outcome, next: nil) },
            purge: { _ in 0 }
        )
        let dispatch = Delivery.Dispatch(queue: queue, sender: Delivery.Sender(send: { _ in .answered(status: 200) }))

        for _ in 1...100 {
            let attempts = try await dispatch.pass(limit: 4)
            try #require(attempts.map(\.message) == leased.map(\.message.id))
        }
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
                .queue(Interface.Path<Delivery.Queue, Delivery.Queue>.root.call(Delivery.Queue.Lease.self, .init(limit: Cardinal(2 as UInt), excluding: [])))
            ]
        )
    }
}
