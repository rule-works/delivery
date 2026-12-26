import Delivery
import Delivery_SQL
import ISO_9075_3
import SQL

extension Delivery.Account {
    struct Finding {
        let records: SQL.Where<Delivery.Account.Record>
    }
}

extension Delivery.Account.Finding: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.`3`.Connection & ~Copyable & ~Escapable) throws(Delivery.Refusal) -> Delivery.Account {
        let found = try Delivery.Refusal.database { () throws(ISO.`9075`.`3`.Error) in
            try records.fetch.one(connection)
        }
        guard let found else { throw .notFound }
        return Delivery.Account(found)
    }
}
