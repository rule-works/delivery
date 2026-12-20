import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
import SQL

extension Delivery.Ledger {
    struct Seen: Sendable {
        let id: Delivery.Message.ID
        let owner: Delivery.Owner
    }
}

extension Delivery.Ledger.Seen: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.Connection & ~Copyable & ~Escapable) throws(Delivery.Refusal) -> Delivery.Message.Detail? {
        let message = Delivery.Message.Record.all.of(id).of(owner)
        let found = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) -> (Delivery.Message.Record, [Delivery.Attempt.Record])? in
            guard let record = try message.fetch.one(connection) else { return nil }
            return (record, try Delivery.Attempt.Record.all.of(message.select { $0.id }).order { $0.number }.limit(record.attempts).fetch.all(connection))
        }
        return found.map { record, attempts in Delivery.Message.Detail(message: .init(record), attempts: attempts.map(Delivery.Attempt.init)) }
    }
}
