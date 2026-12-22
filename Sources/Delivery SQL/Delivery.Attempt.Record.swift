public import Cardinal
public import Delivery
import IETF_RFC_9110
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

extension Delivery.Attempt.Record.Definition {
    package var last: some SQL.Query.Expression<Swift.Bool> { next.is(nil) }

    package var refused: some SQL.Query.Expression<Swift.Bool> {
        status.is(nil) || status < #bind(Delivery.Attempt.Outcome.successes.lowerBound) || status >= #bind(Delivery.Attempt.Outcome.successes.upperBound)
    }
}

extension SQL.Where where From == Delivery.Attempt.Record {
    package func of(_ messages: some SQL.Statement<Swift.String>) -> Self {
        self.where { $0.message.in(messages) }
    }

    package func made(from start: Time.Instant, to end: Time.Instant) -> Self {
        self.where { $0.at >= Delivery.Stamp(start) && $0.at < Delivery.Stamp(end) }
    }
}

extension Delivery.Attempt.Record {
    package static func following(_ record: Self) -> SQL.InsertOf<Self> {
        Self.insert {
            ($0.message, $0.number, $0.at, $0.status, $0.next)
        } select: {
            Delivery.Message.Record.where { $0.id.eq(record.message) && $0.number.eq(record.number) && !$0.made.where { $0.last }.exists() }
                .select { ($0.id, #bind(record.number), #bind(record.at), #bind(record.status), #bind(record.next)) }
        }
    }

    package static func history(of messages: some SQL.Statement<Swift.String>) -> SQL.SelectOf<Self> {
        Self.all.of(messages).order { ($0.message, $0.number) }
    }
}

extension Delivery.Attempt.Record: Swift.Hashable {}
