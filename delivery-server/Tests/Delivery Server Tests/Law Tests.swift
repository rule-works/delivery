import Command
import Delivery
import Delivery_Schema
import Delivery_Store
import Delivery_Test_Support
import Environment
import ISO_9075_3
import PostgreSQL
import PostgreSQL_SQL
import PostgreSQL_Test_Support
import SQL_Test_Support
import Standard_Library_Extensions_Test_Support
import Testing

@testable import Delivery_Server

@Suite(.postgreSQL(), .hang)
struct `Law Tests` {
    @Test
    func `delivery keeps its laws on PostgreSQL`() async throws {
        let violations = try await Delivery.Laws.violations(of: Delivery.Store(PostgreSQL.Test.Database.database))
        #expect(violations == [])
    }

    @Test
    func `the second migration keeps every stored message's body and headers on PostgreSQL`() async throws {
        let database = try #require(PostgreSQL.Test.Database.current)
        #expect(await Delivery.Laws.violations(migrating: Delivery.Store(database)) == [])
    }

    @Test
    func `the migrator keeps the laws of an installed migrator on PostgreSQL`() async throws {
        let violations = try await SQL_Test_Support::Laws.violations(
            installing: Delivery_Schema.migrator(),
            on: PostgreSQL.Test.Database.database,
            schema: { database throws(ISO.`9075`.`3`.Error) in try await database.schema() }
        )
        #expect(violations == [])
    }

    @Test
    func `with --migrate the server migrates the database and ends, without its secret, and refuses to without a database`() async throws {
        let configuration = try #require(PostgreSQL.Test.Database.current).configuration
        let address = "postgres://\(configuration.user)@\(configuration.host):\(configuration.port)/\(configuration.database)?sslmode=disable"
        for _ in 0..<2 {
            var command = try Command::Command.parse(Delivery.Server.Command.self, from: ["--migrate", "--database", address], initial: .init())
            try await command.run()
        }
        let recorded = try await PostgreSQL.Test.Database.database.read { connection throws(ISO.`9075`.`3`.Error) in
            try connection.fetchAll(#"SELECT "name" FROM "_sql_migrations""#) { row throws(ISO.`9075`.`3`.Error) in try row.value(at: 0) }.count
        }
        #expect(recorded > 0)
        await #expect(throws: Delivery.Server.Failure.missing("DELIVERY_DATABASE_URI or POSTGRESQL_ADDON_URI")) {
            var command = try Command::Command.parse(Delivery.Server.Command.self, from: ["--migrate"], initial: .init())
            try await command.run()
        }
    }
}
