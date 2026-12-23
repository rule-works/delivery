public import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Interface

extension Delivery.Messages.Failed: SQL.Reading {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in context: Delivery.Messages.Context) throws(Delivery.Refusal) -> [Delivery.Message.Detail] {
        let listed = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) -> [Delivery.Message.Detail]? in
            if let last = asked.after {
                guard try Delivery.Message.Record.all.of(last).of(context.owner).failed().fetch.exists(connection) else { return nil }
            }
            let failures = Delivery.Message.Record.failures(of: context.owner, after: asked.after, limit: asked.limit)
            let records = try failures.fetch.all(connection, maximum: asked.limit)
            return try Delivery.Message.Record.loaded.values(of: records, from: failures, connection)
        }
        guard let listed else { throw .notFound }
        return listed
    }
}
