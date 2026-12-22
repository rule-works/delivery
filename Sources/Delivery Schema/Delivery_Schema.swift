public import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Migrations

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
            try Delivery_Schema.Version2.up(connection)
        }
        return migrator
    }
}
