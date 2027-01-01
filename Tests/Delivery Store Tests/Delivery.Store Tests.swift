import Delivery
import Delivery_Store
import Delivery_Test_Support
import SQLite
import SQLite_SQL
import Standard_Library_Extensions_Test_Support
import Testing
import Time

@Suite(.hang) struct `Delivery.Store Tests` {
    @Test func `delivery keeps its laws on SQLite`() async throws {
        let violations = try await Delivery.Laws.violations(of: Delivery.Store(try SQLite.Database()))
        #expect(violations == [])
    }

    @Test func `the second migration keeps every stored message's body and headers on SQLite`() async throws {
        #expect(await Delivery.Laws.violations(migrating: Delivery.Store(try SQLite.Database())) == [])
    }

    @Test func `every operation on a database without the schema is unavailable`() async throws {
        let database = try SQLite.Database()
        let now: @Sendable () -> Time.Instant = { .init(secondsSinceUnixEpoch: 86_400) }
        let accounts = Delivery.Accounts(database, now: now, secret: { .init("made") })
        let admission = Delivery.Admission(database)
        let messages = Delivery.Messages(database, owner: .init("a"), now: now, name: { .init("m1") })
        let queue = Delivery.Queue(database, now: now)
        let owner = Delivery.Owner("a")
        let id = Delivery.Message.ID("m1")

        await #expect(throws: Delivery.Refusal.unavailable) { _ = try await accounts.open(owner: owner, allowance: nil) }
        await #expect(throws: Delivery.Refusal.unavailable) { _ = try await accounts.renew(owner: owner) }
        await #expect(throws: Delivery.Refusal.unavailable) { _ = try await accounts.limit(owner: owner, allowance: nil) }
        await #expect(throws: Delivery.Refusal.unavailable) { _ = try await accounts.usage(owner: owner, from: now(), to: now()) }
        await #expect(throws: Delivery.Refusal.unavailable) { _ = try await admission.holder(token: .init("made")) }
        await #expect(throws: Delivery.Refusal.unavailable) { _ = try await admission.account(owner: owner) }
        await #expect(throws: Delivery.Refusal.unavailable) {
            _ = try await messages.publish(draft: .init(destination: try Delivery.Destination("https://example.com/hook")))
        }
        await #expect(throws: Delivery.Refusal.unavailable) { _ = try await messages.message(id: id) }
        await #expect(throws: Delivery.Refusal.unavailable) { _ = try await messages.cancel(id: id) }
        await #expect(throws: Delivery.Refusal.unavailable) { _ = try await messages.failed(limit: 10, after: nil) }
        await #expect(throws: Delivery.Refusal.unavailable) { _ = try await messages.resend(id: id) }
        await #expect(throws: Delivery.Refusal.unavailable) { _ = try await queue.lease(limit: 1, excluding: []) }
        await #expect(throws: Delivery.Refusal.unavailable) { _ = try await queue.record(message: id, number: 1, outcome: .unreachable) }
    }
}
