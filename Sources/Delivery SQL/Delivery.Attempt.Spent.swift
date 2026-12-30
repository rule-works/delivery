public import Delivery
public import SQL
import SQL_Macros
public import Time

extension Delivery.Attempt {
    @Table("spent")
    public struct Spent: SQL::SQL.Table, Swift.Equatable, Swift.Sendable {
        public let owner: Swift.String
        @Column(as: Time.Instant.Offset<Time.Epoch.Unix, Time.Second>.self)
        public let at: Time.Instant
    }
}

extension SQL.Where where From == Delivery.Attempt.Spent {
    package func of(_ owner: Delivery.Owner) -> Self {
        self.where { $0.owner.eq(owner.name) }
    }

    package func made(from start: Time.Instant, to end: Time.Instant) -> Self {
        self.where { $0.at >= Delivery.Stamp(start) && $0.at < Delivery.Stamp(end) }
    }
}

extension Delivery.Attempt.Spent {
    package static func keeping(_ messages: SQL.Where<Delivery.Message.Record>) -> SQL.InsertOf<Self> {
        Self.insert {
            ($0.owner, $0.at)
        } select: {
            messages.join(Delivery.Attempt.Record.all) { $1.message.eq($0.id) }.select { ($0.owner, $1.at) }
        }
    }
}

extension Delivery.Attempt.Spent: Swift.Hashable {}
