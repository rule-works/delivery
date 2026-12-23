public import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Interface

extension Delivery.Messages.Cancel: SQL.Writing {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in context: Delivery.Messages.Context) throws(Delivery.Refusal) -> Delivery.Message.Detail {
        let moment = context.now()
        let (cancelled, exists) = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) -> (Delivery.Message.Detail?, Swift.Bool) in
            let message = Delivery.Message.Record.all.of(asked.id).of(context.owner)
            guard try message.open().cancel(at: moment).changed(connection) > 0 else {
                return (nil, try message.fetch.exists(connection))
            }
            return (try message.fetch.one(connection, as: Delivery.Message.Record.loaded), true)
        }
        guard let cancelled else { throw exists ? .settled : .notFound }
        return cancelled
    }
}
