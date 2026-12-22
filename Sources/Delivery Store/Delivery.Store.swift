public import Delivery
import Delivery_Schema
public import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Migrations

extension Delivery {
    public struct Store<Database: ISO.`9075`.Database>: Sendable {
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
}
