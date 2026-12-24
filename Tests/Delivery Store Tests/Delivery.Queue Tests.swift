import Cardinal
import Delivery
import Delivery_Store
import SQLite
import SQLite_SQL
import Testing
import Throttle
import Time

@Suite struct `Delivery.Queue Tests` {
    static func waits(after moment: Swift.Int64, by backoff: Throttle.Backoff, attempts: Int) async throws -> [Swift.Int64?] {
        let database = try SQLite.Database()
        try await Delivery.Store.install(Delivery.Store(database))
        let now: @Sendable () -> Time.Instant = { .init(secondsSinceUnixEpoch: moment) }
        let messages = Delivery.Messages(database, owner: .init("a"), now: now, name: { .init("m1") })
        let message = try await messages.publish(draft: .init(destination: try Delivery.Destination("https://example.com/hook"), limit: 10))
        let queue = Delivery.Queue(database, backoff: backoff, now: now)
        var waits: [Swift.Int64?] = []
        for number in 1...attempts {
            let attempt = try await queue.record(message: message.id, number: Cardinal(UInt(number)), outcome: .unreachable)
            waits.append(attempt.next.map { $0.seconds - moment })
        }
        return waits
    }

    @Test func `the standard wait is ten seconds first and at most an hour`() {
        #expect(Delivery.Queue.backoff.delay(after: 1) == .seconds(10))
        #expect(Delivery.Queue.backoff.delay(after: 40) == .seconds(3600))
    }

    @Test(.timeLimit(.minutes(1))) func `the next moment is now plus a wait that doubles up to the ceiling`() async throws {
        let backoff = try Throttle.Backoff(first: .seconds(10), ceiling: .seconds(70))
        #expect(try await Self.waits(after: 100, by: backoff, attempts: 6) == [10, 20, 40, 70, 70, 70])
    }

    @Test(.timeLimit(.minutes(1))) func `a wait with a fraction of a second is rounded up to the next whole second`() async throws {
        let backoff = try Throttle.Backoff(first: .milliseconds(1500), ceiling: .seconds(70))
        #expect(try await Self.waits(after: 100, by: backoff, attempts: 2) == [2, 3])
    }

    @Test(.timeLimit(.minutes(1))) func `a wait past the last moment the ledger counts ends at that moment`() async throws {
        let backoff = try Throttle.Backoff(first: .seconds(Swift.Int64.max), ceiling: .seconds(Swift.Int64.max))
        #expect(try await Self.waits(after: 100, by: backoff, attempts: 1) == [Swift.Int64.max - 100])
    }
}
