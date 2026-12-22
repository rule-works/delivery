import Cardinal
import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
import SQL
import Throttle
import Time

extension Delivery.Ledger {
    struct Recording: Sendable {
        let outcome: Delivery.Attempt.Outcome
        let id: Delivery.Message.ID
        let number: Cardinal
        let backoff: Throttle.Backoff
        let moment: Time.Instant
    }
}

extension Delivery.Ledger.Recording: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.Connection & ~Copyable & ~Escapable) throws(Delivery.Refusal) -> Delivery.Attempt {
        let limit = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
            try Delivery.Message.Record.all.of(id).lease(until: Delivery.Message.Record.free).returning { $0.attempts }.fetch.one(connection)
        }
        guard let limit else { throw .notFound }
        let next: Time.Instant? =
            Delivery.Attempt.Outcome.delivered(outcome) || number >= limit
            ? nil
            : moment.advanced(by: backoff.delay(after: number))
        let attempt = Delivery.Attempt(message: id, number: number, at: moment, outcome: outcome, next: next)
        let kept = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
            try Delivery.Attempt.Record.following(.init(attempt)).changed(connection)
        }
        guard kept > 0 else { throw .unreadable("attempt \(number) is not the next attempt of this message") }
        return attempt
    }
}
