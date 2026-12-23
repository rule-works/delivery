public import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Interface

extension Delivery.Messages.Resend: SQL.Writing {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in context: Delivery.Messages.Context) throws(Delivery.Refusal) -> Delivery.Message {
        let (moment, id) = (context.now(), try context.name())
        let (failed, exists) = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
            let message = Delivery.Message.Record.all.of(asked.id).of(context.owner)
            let failed = try message.failed().fetch.one(connection)
            let exists = try message.fetch.exists(connection)
            return (failed, exists)
        }
        guard let failed else { throw exists ? .settled : .notFound }
        let message = Delivery.Message(failed)
        let draft = Delivery.Message.Draft(
            destination: message.destination,
            method: message.method,
            headers: message.headers,
            body: message.body,
            due: nil,
            limit: message.limit
        )
        return try Delivery.Ledger.Publishing(draft: draft, id: id, owner: context.owner, moment: moment).run(connection)
    }
}
