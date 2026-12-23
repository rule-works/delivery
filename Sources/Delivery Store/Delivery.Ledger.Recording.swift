import Cardinal
import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
import Lease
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
        let kept: Delivery.Attempt.Record
        do throws(Lease.Refusal) {
            kept = try Delivery.Message.Record.record(
                number,
                of: id.text,
                verdict: Delivery.Attempt.Outcome.delivered(outcome) ? .accepted : .rejected,
                delay: backoff.delay(after: number),
                at: moment,
                on: connection
            ) { next in
                .init(.init(message: id, number: number, at: moment, outcome: outcome, next: next))
            }
        } catch {
            switch error {
            case .notFound: throw .notFound
            case .misnumbered(let number): throw .unreadable("attempt \(number) is not the next attempt of this message")
            case .unavailable: throw .unavailable
            }
        }
        return Delivery.Attempt(message: id, number: number, at: moment, outcome: outcome, next: kept.next)
    }
}
