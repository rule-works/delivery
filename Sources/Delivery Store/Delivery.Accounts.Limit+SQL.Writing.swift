public import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Interface

extension Delivery.Accounts.Limit: SQL.Writing {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in _: Delivery.Accounts.Context) throws(Delivery.Refusal) -> Delivery.Account.Limit {
        let changed = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
            try Delivery.Account.Record.all.of(asked.owner).limit(to: asked.allowance).changed(connection)
        }
        guard changed > 0 else { throw .notFound }
        return .init(allowance: asked.allowance)
    }
}
