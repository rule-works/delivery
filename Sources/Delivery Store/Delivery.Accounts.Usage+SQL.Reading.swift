public import Delivery
import Delivery_SQL
public import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Interface

extension Delivery.Accounts.Usage: SQL.Reading {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in _: Delivery.Accounts.Context) throws(ISO.`9075`.Error) -> Delivery.Usage {
        let attempts = try Delivery.Attempt.Record.all.made(from: asked.from, to: asked.to)
            .of(Delivery.Message.Record.all.of(asked.owner).select { $0.id })
            .fetch.count(connection)
        return Delivery.Usage(attempts: attempts)
    }
}
