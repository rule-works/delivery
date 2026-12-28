public import Delivery
import Delivery_SQL
import ISO_9075_3
import Lease
public import SQL
public import SQL_Interface

extension Delivery.Accounts.Close: SQL.Writing {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in _: Delivery.Accounts.Context) throws(Delivery.Refusal) -> Delivery.Account.Closure {
        let closed = try Delivery.Refusal.database { () throws(ISO.`9075`.`3`.Error) -> Delivery.Account.Closure? in
            guard try Delivery.Account.Record.all.of(asked.owner).delete().changed(connection) > 0 else { return nil }
            let messages = Delivery.Message.Record.all.of(asked.owner)
            try messages.hold(until: Lease.free).execute(connection)
            return .init(messages: try Delivery.Ledger.Erasing(records: messages).run(connection))
        }
        guard let closed else { throw .notFound }
        return closed
    }
}
