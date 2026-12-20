import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
import SQL
import Time

extension Delivery.Ledger {
    struct Cancelling: Sendable {
        let id: Delivery.Message.ID
        let owner: Delivery.Owner
        let moment: Time.Instant
    }
}

extension Delivery.Ledger.Cancelling: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.Connection & ~Copyable & ~Escapable) throws(Delivery.Refusal) -> Delivery.Message.Detail {
        let message = Delivery.Message.Record.all.of(id).of(owner)
        let cancelled = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
            try message.open().cancel(at: Delivery.Ledger.seconds(moment)).returning { $0 }.fetch.one(connection)
        }
        guard let cancelled else {
            throw try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in try message.fetch.exists(connection) } ? .settled : .notFound
        }
        let attempts = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
            try Delivery.Attempt.Record.all.of(message.select { $0.id }).order { $0.number }.limit(cancelled.attempts).fetch.all(connection)
        }
        return Delivery.Message.Detail(message: .init(cancelled), attempts: attempts.map(Delivery.Attempt.init))
    }
}
