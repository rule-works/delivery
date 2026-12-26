import Cardinal
import Delivery
import Delivery_SQL
import ISO_9075_3
import SQL
import Time

extension Delivery.Ledger {
    struct Exhausted: Sendable {
        let owner: Delivery.Owner
        let moment: Time.Instant
    }
}

extension Delivery.Ledger.Exhausted: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.`3`.Connection & ~Copyable & ~Escapable) throws(ISO.`9075`.`3`.Error) -> Swift.Bool {
        guard let allowance = try Delivery.Account.Record.all.of(owner).held().fetch.one(connection)?.allowance else { return false }
        let day = moment.day
        let used = try Delivery.Attempt.Record.all.made(from: day.lowerBound, to: day.upperBound).of(owner).fetch.count(connection)
        return try used + Delivery.Message.Record.all.of(owner).open().fetch.count(connection) >= allowance
    }
}
