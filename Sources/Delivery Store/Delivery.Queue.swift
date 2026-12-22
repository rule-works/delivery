public import Delivery
public import ISO_9075_Call_Level_Interface
import SQL
public import Throttle
public import Time

extension Delivery.Queue {
    public init(
        _ database: some ISO.`9075`.Database,
        backoff: Throttle.Backoff = Delivery.Backoff.standard,
        now: @escaping @Sendable () -> Time.Instant
    ) {
        self.init(
            lease: { input throws(Delivery.Refusal) in
                let moment = now()
                return try await database.write(Delivery.Ledger.Leasing(limit: input.limit, moment: moment))
            },
            record: { input throws(Delivery.Refusal) in
                let moment = now()
                return try await database.write(
                    Delivery.Ledger.Recording(outcome: input.outcome, id: input.message, number: input.number, backoff: backoff, moment: moment)
                )
            }
        )
    }
}
