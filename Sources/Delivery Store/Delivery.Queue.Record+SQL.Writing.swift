public import Delivery
import ISO_9075_3
public import SQL
public import SQL_Interface

extension Delivery.Queue.Record: SQL.Writing {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in context: Delivery.Queue.Context) throws(Delivery.Refusal) -> Delivery.Attempt {
        try Delivery.Ledger.Recording(outcome: asked.outcome, id: asked.message, number: asked.number, backoff: context.backoff, moment: context.now()).run(connection)
    }
}
