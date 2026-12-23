public import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Interface

extension Delivery.Admission.Holder: SQL.Reading {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in _: Void) throws(Delivery.Refusal) -> Delivery.Account {
        let found = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
            try Delivery.Account.Record.all.holding(asked.token).fetch.one(connection)
        }
        guard let found else { throw .notFound }
        return Delivery.Account(found)
    }
}
