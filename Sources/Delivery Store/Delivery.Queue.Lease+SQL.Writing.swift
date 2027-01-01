public import Delivery
import ISO_9075_3
public import SQL
public import SQL_Interface

extension Delivery.Queue.Lease: SQL.Writing {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in context: Delivery.Queue.Context) throws(Delivery.Refusal) -> [Delivery.Message.Leased] {
        try Delivery.Ledger.Leasing(limit: asked.limit, origins: asked.origins, moment: context.now()).run(connection)
    }
}
