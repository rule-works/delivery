public import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Interface
import Secret

extension Delivery.Accounts.Renew: SQL.Writing {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in context: Delivery.Accounts.Context) throws(Delivery.Refusal) -> Delivery.Account.Credentials {
        let token = try context.secret()
        guard !token.text.isEmpty else { throw .unreadable("an account has an owner and a token") }
        let renewed = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
            try Delivery.Account.Record.all.of(asked.owner).renew(token).returning { ($0.current, $0.next) }.fetch.one(connection)
        }
        guard let renewed else { throw .notFound }
        return .init(token: token, signing: .init(current: renewed.0, next: renewed.1))
    }
}
