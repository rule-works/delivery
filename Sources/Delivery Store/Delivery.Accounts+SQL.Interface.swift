public import Delivery
public import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Interface
public import Secret
public import Time

extension Delivery.Accounts: SQL.Interface {
    public init(
        _ database: some ISO.`9075`.Database,
        now: @escaping @Sendable () -> Time.Instant,
        secret: @escaping @Sendable () throws(Delivery.Refusal) -> Secret.Token
    ) {
        self.init(over: database, in: { Context(now: now, secret: secret) })
    }
}
