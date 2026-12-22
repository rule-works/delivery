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
            let taken = try Delivery.Message.Record.leasing(at: now, until: now + Delivery.Ledger.hold, limit: Swift.Int(clamping: limit))
                .returning { $0.id }
                .fetch.all(connection)
            return try Delivery.Message.Record.numbered(taken).fetch.all(connection, maximum: limit)
        }
        return leased.map { record, number in
            Delivery.Message.Leased(message: .init(record), owner: .init(record.owner), number: Cardinal(Swift.UInt(clamping: number)))
        }
    }
}
