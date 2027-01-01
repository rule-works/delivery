import Delivery_Schema
import File_System
import ISO_9075_11
import SQL
import SQL_Macros
import SQL_Migrations
import SQL_Test_Support
import SQLite
import SQLite_SQL
import Standard_Library_Extensions_Test_Support
import Testing

@Suite(.hang) struct `Delivery_Schema Tests` {
    @Test func `the migrator holds one migration per version, in order`() {
        #expect(Delivery_Schema.migrator(for: SQLite.Database.self).names == ["Delivery 1", "Delivery 2", "Delivery 3"])
    }

    @Test func `a fresh SQLite database holds the recorded schema`() async throws {
        let database = try SQLite.Database()
        try await Delivery_Schema.migrator().migrate(database)
        let schema = try await database.schema()
        let snapshot = File.Path("\(Self.root)/Tests/Delivery Schema Tests/__Snapshots__/schema.txt")
        let recorded = Self.text(at: snapshot) ?? ""
        let violations = SQL_Test_Support::Laws.violations(of: schema, snapshot: recorded, ignoring: ["_sql_migrations"])
        if !violations.isEmpty {
            try File(snapshot).write.atomic(ISO.`9075`.`11`.Schema(tables: schema.tables.filter { $0.name != "_sql_migrations" }).description)
        }
        #expect(violations.isEmpty, "the schema changed: __Snapshots__/schema.txt is re-recorded; commit it")
    }

    @Test func `the lock names every migration in the order it runs, and none has changed since`() async throws {
        let locked = try #require(Self.text(at: File.Path("\(Self.root)/Sources/Delivery Schema/Migrations.lock")))
        let migrator = Delivery_Schema.migrator(for: SQL.Recording.self)
        let violations = try await SQL_Test_Support::Laws.violations(of: migrator, locked: locked)
        let lock = try await SQL_Test_Support::Laws.lock(of: migrator)
        #expect(violations.isEmpty, "Migrations.lock should read:\n\(lock)")
    }

    @Test func `the migrator keeps the laws of an installed migrator`() async throws {
        let violations = try await SQL_Test_Support::Laws.violations(
            installing: Delivery_Schema.migrator(),
            on: try SQLite.Database(),
            schema: { database throws(ISO.`9075`.`3`.Error) in try await database.schema() }
        )
        #expect(violations == [])
    }

    static var root: Swift.String {
        Swift.String(#filePath).split(omittingEmptySubsequences: false, whereSeparator: { $0 == "/" || $0 == "\\" })
            .dropLast(3).joined(separator: "/")
    }

    static func text(at path: File.Path) -> Swift.String? {
        do throws(Either<File.System.Read.Full.Error, Never>) {
            return try File(path).read.full { view in
                var storage = [Swift.UInt8]()
                storage.reserveCapacity(view.count)
                for index in view.indices { storage.append(view[index].bitPattern) }
                return Swift.String(decoding: storage, as: Swift.UTF8.self)
            }
        } catch {
            return nil
        }
    }
}
