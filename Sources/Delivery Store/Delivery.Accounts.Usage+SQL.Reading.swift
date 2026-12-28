public import Delivery
import Delivery_SQL
public import ISO_9075_3
public import SQL
public import SQL_Interface

extension Delivery.Accounts.Usage: SQL.Reading {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in _: Delivery.Accounts.Context) throws(ISO.`9075`.`3`.Error) -> Delivery.Usage {
        let attempts = try Delivery.Attempt.Record.all.made(from: asked.from, to: asked.to).of(asked.owner).fetch.count(connection)
        let deleted = try Delivery.Attempt.Spent.all.of(asked.owner).made(from: asked.from, to: asked.to).fetch.count(connection)
        return Delivery.Usage(attempts: Cardinal(Swift.UInt(attempts + deleted)))
    }
}
