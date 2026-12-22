import Delivery
import Delivery_Schema
import Delivery_Store
import Delivery_Test_Support
import ISO_9075_Call_Level_Interface
import PostgreSQL
import PostgreSQL_SQL
import PostgreSQL_Test_Support
import SQL_Test_Support
import Testing

@Suite(.postgreSQL(), .timeLimit(.minutes(2)))
struct `Law Tests` {
    @Test
    func `delivery keeps its laws on PostgreSQL`() async throws {
        let violations = try await Delivery.Laws.violations(of: Delivery.Store(PostgreSQL.Test.Database.database))
        #expect(violations == [])
    }

    @Test
    func `the second migration keeps every stored message's body and headers on PostgreSQL`() async throws {
        #expect(await Delivery.Laws.violations(migrating: Delivery.Store(PostgreSQL.Test.Database.database)) == [])
    }

    @Test
    func `the migrator keeps the laws of an installed migrator on PostgreSQL`() async throws {
        let violations = try await SQL_Test_Support::Laws.violations(
            installing: Delivery_Schema.migrator(),
            on: PostgreSQL.Test.Database.database,
            schema: { database throws(ISO.`9075`.Error) in try await database.schema() }
        )
        #expect(violations == [])
    }
}
