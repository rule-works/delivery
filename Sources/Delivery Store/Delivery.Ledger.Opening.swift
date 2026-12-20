import Cardinal
import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
import SQL
import Time

extension Delivery.Ledger {
    struct Opening: Sendable {
        let credentials: Delivery.Account.Credentials
        let owner: Delivery.Owner
        let allowance: Cardinal?
        let moment: Time.Instant
    }
}

extension Delivery.Ledger.Opening: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.Connection & ~Copyable & ~Escapable) throws(Delivery.Refusal) -> Delivery.Account.Credentials {
        guard !owner.name.isEmpty, !credentials.token.isEmpty else { throw .unreadable("an account has an owner and a token") }
        let record = Delivery.Account.Record(
            owner: owner,
            token: Delivery.Ledger.digest(of: credentials.token),
            signing: credentials.signing,
            allowance: allowance,
            opened: Delivery.Ledger.seconds(moment)
        )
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
