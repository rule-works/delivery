public import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Migrations
import Standard_Library_Extensions

public enum Delivery_Schema {}

extension Delivery_Schema {
    public static func migrator<Database: ISO.`9075`.Database>(
        for database: Database.Type = Database.self
    ) -> SQL.Migrator<Database> {
        var migrator = SQL.Migrator<Database>()
        migrator.register("Delivery 1") { (connection: borrowing Database.Connection) throws(ISO.`9075`.Error) in
            for statement in Delivery_Schema.Version1.statements {
                _ = try connection.execute(statement.query)
            }
        }
        migrator.register("Delivery 2") { (connection: borrowing Database.Connection) throws(ISO.`9075`.Error) in
            for statement in Delivery_Schema.Version2.before { try statement.execute(connection) }
            let ids = try Delivery_Schema.Version2.ids.fetch.all(connection, maximum: .max)
            try ids.forEach(maximum: Int(clamping: Delivery_Schema.Version2.page)) { page throws(ISO.`9075`.Error) in
                guard let first = page.first, let last = page.last else { return }
                let bodies = try Delivery_Schema.Version2.bodies(from: first, to: last).fetch.all(connection, maximum: Delivery_Schema.Version2.page)
                let moves = bodies.map { Delivery_Schema.Version2.moving($0.0, body: $0.1) }
                for statement in moves { try statement.execute(connection) }
            }
            for statement in Delivery_Schema.Version2.after { try statement.execute(connection) }
        }
        return migrator
    }
}
