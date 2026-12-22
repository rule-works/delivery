import Cardinal
import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
import SQL

extension Delivery.Ledger {
    struct Detail: Sendable {
        let id: Delivery.Message.ID
        let owner: Delivery.Owner
    }
}

extension Delivery.Ledger.Detail: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.Connection & ~Copyable & ~Escapable) throws(ISO.`9075`.Error) -> Delivery.Message.Detail? {
        let message = Delivery.Message.Record.all.of(id).of(owner)
        guard let record = try message.fetch.one(connection) else { return nil }
        let attempts = try Delivery.Attempt.Record.history(of: message.select { $0.id }, limit: record.attempts)
            .fetch.all(connection, maximum: Cardinal(Swift.UInt(clamping: record.attempts)))
        return Delivery.Message.Detail(message: .init(record), attempts: attempts.map(Delivery.Attempt.init))
    }
}
