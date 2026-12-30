public import Delivery
import Delivery_Schema
public import ISO_9075_3
public import SQL
public import SQL_Migrations

extension Delivery {
    public struct Store<Database: ISO.`9075`.`3`.Database>: Sendable {
        public let database: Database

        public init(_ database: Database) {
            self.database = database
        }
    }
}

extension Delivery.Store {
    public static func install(_ store: Self) async throws(SQL.Migrator<Database>.Error) {
        try await Delivery_Schema.migrator(for: Database.self).migrate(store.database)
    }

    package static func seed(
        _ store: Self,
        messages: [(id: Swift.String, headers: Swift.String, body: Swift.String)],
        of owner: Delivery.Owner
    ) async throws(SQL.Migrator<Database>.Error) {
        let statements = messages.map { Delivery_Schema.Version1.message($0.id, of: owner.name, headers: $0.headers, body: $0.body) }
        try await Delivery_Schema.migrator(for: Database.self).migrate(store.database, before: "Delivery 2")
        do throws(ISO.`9075`.`3`.Error) {
            try await store.database.write { (connection: borrowing Database.Connection) throws(ISO.`9075`.`3`.Error) in
                try statements.execute(connection)
            }
        } catch {
            throw .database(error)
        }
    }
}

extension Delivery.Store: Swift.Equatable where Database: Swift.Equatable {}
extension Delivery.Store: Swift.Hashable where Database: Swift.Hashable {}
