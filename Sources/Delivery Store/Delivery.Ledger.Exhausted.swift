import Cardinal
import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
import SQL
import Time

extension Delivery.Ledger {
    struct Exhausted: Sendable {
        let owner: Delivery.Owner
        let moment: Time.Instant
    }
}

extension Delivery.Ledger.Exhausted: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.Connection & ~Copyable & ~Escapable) throws(ISO.`9075`.Error) -> Swift.Bool {
        guard let allowance = try Delivery.Account.Record.all.of(owner).held().fetch.one(connection)?.allowance else { return false }
        let day = Swift.Int64(Time.Conversion.Seconds.day)
        let start = Time.Instant(secondsSinceUnixEpoch: moment.seconds / day * day)
        let messages = Delivery.Message.Record.all.of(owner)
        let used = try Delivery.Attempt.Record.all.made(from: start, to: start.advanced(by: .seconds(day))).of(messages.select { $0.id }).fetch.count(connection)
        return try used + messages.open().fetch.count(connection) >= allowance
    }
}
