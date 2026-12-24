import Cardinal
import Delivery
import Delivery_SQL
import ISO_9075_3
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

extension Delivery.Ledger.Recording {
    var wait: Swift.Duration {
        let (seconds, attoseconds) = backoff.delay(after: number).components
        let whole = attoseconds > 0 && seconds < Swift.Int64.max ? seconds + 1 : seconds
        let room = Swift.Int64.max.subtractingReportingOverflow(moment.seconds)
        return .seconds(room.overflow ? whole : min(whole, room.partialValue))
    }
}

extension Delivery.Ledger.Recording: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.`3`.Connection & ~Copyable & ~Escapable) throws(Delivery.Refusal) -> Delivery.Attempt {
        let kept: Delivery.Attempt.Record
        do throws(Lease.Refusal) {
            kept = try Delivery.Message.Record.record(
                number,
                of: id.text,
                verdict: Delivery.Attempt.Outcome.delivered(outcome) ? .accepted : .rejected,
                delay: wait,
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
