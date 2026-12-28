public import Cardinal
public import Delivery
import ISO_9075_3
public import SQL
public import SQL_Interface

extension Delivery.Queue.Purge: SQL.Writing {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in context: Delivery.Queue.Context) throws(Delivery.Refusal) -> Cardinal {
        try Delivery.Refusal.database { () throws(ISO.`9075`.`3`.Error) in
            try Delivery.Ledger.Purging(limit: asked.limit, moment: context.now()).run(connection)
        }
    }
}
