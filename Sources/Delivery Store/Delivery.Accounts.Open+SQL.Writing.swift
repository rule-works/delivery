public import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Interface
import Secret

extension Delivery.Accounts.Open: SQL.Writing {
    public static func answer(_ asked: Input, _ connection: borrowing some SQL.Connection, in context: Delivery.Accounts.Context) throws(Delivery.Refusal) -> Delivery.Account.Credentials {
        let moment = context.now()
        let credentials = Delivery.Account.Credentials(token: try context.secret(), signing: .init(current: .init(try context.secret().text), next: .init(try context.secret().text)))
        guard !asked.owner.name.isEmpty, !credentials.token.text.isEmpty else { throw .unreadable("an account has an owner and a token") }
        let record = Delivery.Account.Record(owner: asked.owner, credentials: credentials, allowance: asked.allowance, opened: moment)
        let opened = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
            try Delivery.Account.Record.insert {
                record
            } existing: {
                $0.owner
            }.changed(connection)
        }
        guard opened > 0 else { throw .unreadable("the account exists") }
        return credentials
    }
}
