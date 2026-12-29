import Cardinal
import Delivery
import Delivery_SQL
import ISO_9075_3
import SQL
import Time

extension Delivery.Ledger {
    struct Exhausted: Sendable {
        let owner: Delivery.Owner
        let day: Swift.Range<Time.Instant>
    }
}

extension Delivery.Ledger.Exhausted: SQL.Transaction {
    func run(_ connection: borrowing some ISO.`9075`.`3`.Connection & ~Copyable & ~Escapable) throws(ISO.`9075`.`3`.Error) -> Swift.Bool {
        guard let allowance = try Delivery.Account.Record.all.of(owner).held().fetch.one(connection)?.allowance else { return false }
        let used = try Delivery.Attempt.Record.all.made(from: day.lowerBound, to: day.upperBound).of(owner).fetch.count(connection)
        let open = try Delivery.Message.Record.all.of(owner).open().fetch.count(connection)
        let deleted = try Delivery.Attempt.Spent.all.of(owner).made(from: day.lowerBound, to: day.upperBound).fetch.count(connection)
        return used.add.saturating(deleted).add.saturating(open) >= allowance
    }
}
