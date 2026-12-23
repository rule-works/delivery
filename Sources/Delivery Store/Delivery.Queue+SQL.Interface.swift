public import Delivery
public import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Interface
public import Throttle
public import Time

extension Delivery.Queue: SQL.Interface {
    public init(
        _ database: some ISO.`9075`.Database,
        backoff: Throttle.Backoff = Delivery.Backoff.standard,
        now: @escaping @Sendable () -> Time.Instant
    ) {
        self.init(over: database, in: { Context(backoff: backoff, now: now) })
    }
}
