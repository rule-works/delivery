import Cardinal
import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
import SQL
import Time

extension Delivery.Ledger {
    struct Leasing: Sendable {
        let limit: Cardinal
        let moment: Time.Instant
    }
}

extension Delivery.Ledger.Leasing: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.Connection & ~Copyable & ~Escapable) throws(Delivery.Refusal) -> [Delivery.Message.Leased] {
        let now = Delivery.Ledger.seconds(moment)
        let leased = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
            try Delivery.Message.Record.leasing(at: now, until: now + Delivery.Ledger.hold, limit: Swift.Int(clamping: limit))
                .returning { ($0, $0.number) }
                .fetch.all(connection)
        }
        return leased.sorted { ($0.0.due, $0.0.id) < ($1.0.due, $1.0.id) }.map { record, number in
            Delivery.Message.Leased(message: .init(record), owner: .init(record.owner), number: Cardinal(Swift.UInt(clamping: number)))
        }
    }
}
