import Delivery
import Delivery_Store
import Delivery_Test_Support
import SQLite
import SQLite_SQL
import Testing

@Suite(.timeLimit(.minutes(1))) struct `Delivery.Store Tests` {
    @Test func `delivery keeps its laws on SQLite`() async throws {
        let violations = try await Delivery.Laws.violations(of: Delivery.Store(try SQLite.Database()))
        #expect(violations == [])
    }

    @Test func `the second migration keeps every stored message's body and headers on SQLite`() async throws {
        #expect(await Delivery.Laws.violations(migrating: Delivery.Store(try SQLite.Database())) == [])
    }
}
