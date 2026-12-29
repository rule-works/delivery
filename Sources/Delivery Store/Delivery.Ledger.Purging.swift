import Delivery
import Delivery_SQL
import ISO_9075_3
import Lease
import SQL
import Time

extension Delivery.Ledger {
    struct Purging: Sendable {
        let limit: Cardinal
        let moment: Time.Instant
    }
}

extension Delivery.Ledger.Purging: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.`3`.Connection & ~Copyable & ~Escapable) throws(ISO.`9075`.`3`.Error) -> Cardinal {
        let cutoff = moment.advanced(by: .zero - Delivery.Queue.retention)
        guard try Delivery.Message.Record.expire(by: cutoff, limit: limit).changed(connection) > 0 else { return 0 }
        return try Delivery.Ledger.Erasing(records: Delivery.Message.Record.withdrawn).run(connection)
    }
}
