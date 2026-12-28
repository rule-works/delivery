public import Cardinal
public import Delivery
import IETF_RFC_9110
public import Lease
public import SQL
import SQL_Macros
public import Time

extension Delivery.Attempt {
    @Table("attempts")
    public struct Record: SQL::SQL.Table, Swift.Equatable, Swift.Sendable {
        public let message: Swift.String
        public let number: Cardinal
        @Column(as: Time.Instant.Offset<Time.Epoch.Unix, Time.Second>.self)
        public let at: Time.Instant
        public let status: Swift.Int?
        @Column(as: Time.Instant.Offset<Time.Epoch.Unix, Time.Second>?.self)
        public let next: Time.Instant?

        package init(_ attempt: Delivery.Attempt) {
            message = attempt.message.text
            number = attempt.number
            at = attempt.at
            switch attempt.outcome {
            case .answered(let status): self.status = status.code
            case .unreachable: status = nil
            }
            next = attempt.next
        }
    }
}

extension Delivery.Attempt {
    package init(_ record: Record) {
        self.init(
            message: .init(record.message),
            number: record.number,
            at: record.at,
            outcome: record.status.map { .answered(status: .init($0)) } ?? .unreachable,
            next: record.next
        )
    }
}

extension Delivery.Attempt.Record: Lease.Attempt {
    public typealias Row = Delivery.Message.Record

    public static var row: KeyPath<Definition, SQL.Columns.Stored<Self, Swift.String>> { \.message }

    public static var number: KeyPath<Definition, SQL.Columns.Stored<Self, Cardinal>> { \.number }

    public static var next: KeyPath<Definition, SQL.Columns.Stored<Self, Lease.Stamp?>> { \.next }
}

extension Delivery.Attempt.Record.Definition {
    package var last: some SQL.Query.Expression<Swift.Bool> { next.is(nil) }

    package var refused: some SQL.Query.Expression<Swift.Bool> {
        status.is(nil) || status < #bind(IETF.RFC.`9110`.Status.successfulCodes.lowerBound) || status >= #bind(IETF.RFC.`9110`.Status.successfulCodes.upperBound)
    }
}

extension SQL.Where where From == Delivery.Attempt.Record {
    package func of(_ owner: Delivery.Owner) -> Self {
        self.where { $0.message.in(Delivery.Message.Record.all.of(owner).select { $0.id }) }
    }

    package func of(_ messages: SQL.Where<Delivery.Message.Record>) -> Self {
        self.where { $0.message.in(messages.select { $0.id }) }
    }

    package func made(from start: Time.Instant, to end: Time.Instant) -> Self {
        self.where { $0.at >= Delivery.Stamp(start) && $0.at < Delivery.Stamp(end) }
    }
}

extension Delivery.Attempt.Record {
    package static func removal(of messages: SQL.Where<Delivery.Message.Record>) -> SQL.DeleteOf<Self> {
        Self.all.of(messages).delete()
    }
}

extension Delivery.Attempt.Record: Swift.Hashable {}
