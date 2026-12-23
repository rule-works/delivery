public import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Interface

extension Delivery.Messages.Publish: SQL.Writing {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in context: Delivery.Messages.Context) throws(Delivery.Refusal) -> Delivery.Message {
        let (moment, id) = (context.now(), try context.name())
        guard asked.draft.limit >= 1 else { throw .unreadable("a message has at least one attempt") }
        return try Delivery.Ledger.Publishing(draft: asked.draft, id: id, owner: context.owner, moment: moment).run(connection)
    }
}
