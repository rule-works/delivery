import Cardinal
import Delivery
import Delivery_SQL
import Delivery_Store
import ISO_9075_3
import SQL
import SQLite
import SQLite_SQL
import Standard_Library_Extensions_Test_Support
import Testing
import Time

@Suite(.hang) struct `Delivery.Messages Tests` {
    @Test func `cancelling a message that was tried keeps its attempts`() async throws {
        let database = try SQLite.Database()
        try await Delivery.Store.install(Delivery.Store(database))
        let moment = Time.Instant(secondsSinceUnixEpoch: 86_400)
        let now: @Sendable () -> Time.Instant = { moment }
        _ = try await Delivery.Accounts(database, now: now, secret: { .init("made") }).open(owner: .init("a"), allowance: nil)
        let messages = Delivery.Messages(database, owner: .init("a"), now: now, name: { .init("m1") })
        let queue = Delivery.Queue(database, now: now)
        _ = try await messages.publish(
            draft: .init(destination: try Delivery.Destination("https://example.com/hook"), method: .post, headers: [], body: [], due: nil, limit: 3)
        )
        _ = try await queue.lease(limit: 1, excluding: [])
        _ = try await queue.record(message: .init("m1"), number: 1, outcome: .unreachable)
        let numbers = try await database.read { (connection: borrowing SQLite.Database.Connection) throws(ISO.`9075`.`3`.Error) in
            try Delivery.Attempt.Record.all.select { $0[keyPath: Delivery.Attempt.Record.number] }.fetch.all(connection, maximum: 10)
        }
        #expect(numbers == [1])

        let cancelled = try await messages.cancel(id: .init("m1"))

        #expect(cancelled.attempts.map(\.outcome) == [.unreachable])
    }

    @Test func `publishing at a moment whose day does not end is refused`() async throws {
        let database = try SQLite.Database()
        try await Delivery.Store.install(Delivery.Store(database))
        let messages = Delivery.Messages(database, owner: .init("a"), now: { Time.Instant(secondsSinceUnixEpoch: .max) }, name: { .init("m1") })
        let draft = Delivery.Message.Draft(destination: try Delivery.Destination("https://example.com/hook"), method: .post, headers: [], body: [], due: nil, limit: 3)

        await #expect(throws: Delivery.Refusal.unreadable("the day of this moment ends past the last moment")) {
            try await messages.publish(draft: draft)
        }
    }
}
