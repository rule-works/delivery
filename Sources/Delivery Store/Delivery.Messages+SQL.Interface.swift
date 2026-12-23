public import Delivery
public import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Interface
public import Time

extension Delivery.Messages: SQL.Interface {
    public init(
        _ database: some ISO.`9075`.Database,
        owner: Delivery.Owner,
        now: @escaping @Sendable () -> Time.Instant,
        name: @escaping @Sendable () throws(Delivery.Refusal) -> Delivery.Message.ID
    ) {
        self.init(over: database, in: { Context(owner: owner, now: now, name: name) })
    }
}
