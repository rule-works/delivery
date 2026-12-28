import Delivery
import Delivery_SQL
import ISO_9075_3
import SQL

extension Delivery.Ledger {
    struct Erasing {
        let records: SQL.Where<Delivery.Message.Record>
    }
}

extension Delivery.Ledger.Erasing: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.`3`.Connection & ~Copyable & ~Escapable) throws(ISO.`9075`.`3`.Error) -> Cardinal {
        try Delivery.Attempt.Spent.keeping(records).execute(connection)
        try Delivery.Attempt.Record.removal(of: records).execute(connection)
        return Cardinal(Swift.UInt(try records.delete().changed(connection)))
    }
}
