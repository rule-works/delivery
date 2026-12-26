public import Delivery
import Delivery_SQL
public import SQL
public import SQL_Interface

extension Delivery.Admission.Holder: SQL.Reading {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in _: Void) throws(Delivery.Refusal) -> Delivery.Account {
        try Delivery.Account.Finding(records: Delivery.Account.Record.all.holding(asked.token)).run(connection)
    }
}
