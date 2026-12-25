import Cardinal
import Delivery
import Delivery_SQL
import ISO_9075_3
import Lease
import SQL
import Time

extension Delivery.Ledger {
    struct Leasing: Sendable {
        let limit: Cardinal
        let moment: Time.Instant
    }
}

extension Delivery.Ledger.Leasing: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.`3`.Connection & ~Copyable & ~Escapable) throws(Delivery.Refusal) -> [Delivery.Message.Leased] {
        let leased = try Delivery.Refusal.database { () throws(ISO.`9075`.`3`.Error) in
            try Delivery.Message.Record.all.open()
                .leased(at: moment, until: moment.advanced(by: Delivery.Ledger.hold), limit: limit, on: connection)
        }
        return leased.map { record, number in
            Delivery.Message.Leased(message: .init(record), owner: .init(record.owner), number: number)
        }
    }
}
