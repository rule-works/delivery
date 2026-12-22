import Cardinal
public import Delivery
public import SQL
import SQL_Macros
import Time

extension Delivery.Attempt {
    @Table("attempts")
    public struct Record: SQL::SQL.Table, Swift.Equatable, Swift.Sendable {
        public let message: Swift.String
        public let number: Swift.Int
        public let at: Swift.Int
        public let status: Swift.Int?
        public let next: Swift.Int?

        package init(_ attempt: Delivery.Attempt) {
            message = attempt.message.text
            number = Swift.Int(clamping: attempt.number)
            at = Swift.Int(attempt.at.seconds)
            switch attempt.outcome {
            case .answered(let status): self.status = status
            case .unreachable: status = nil
            }
            next = attempt.next.map { Swift.Int($0.seconds) }
        }
    }
}

extension Delivery.Attempt {
    package init(_ record: Record) {
        self.init(
            message: .init(record.message),
            number: Cardinal(Swift.UInt(clamping: record.number)),
            at: .init(secondsSinceUnixEpoch: Swift.Int64(record.at)),
            outcome: record.status.map { .answered(status: $0) } ?? .unreachable,
            next: record.next.map { .init(secondsSinceUnixEpoch: Swift.Int64($0)) }
        )
    }
}

extension Delivery.Attempt.Record.Definition {
    package var last: some SQL.Query.Expression<Swift.Bool> { next.is(nil) }

    package var refused: some SQL.Query.Expression<Swift.Bool> {
        status.is(nil) || status < #bind(200) || status >= #bind(300)
    }
}

extension SQL.Where where From == Delivery.Attempt.Record {
    package func of(_ messages: some SQL.Statement<Swift.String>) -> Self {
        self.where { $0.message.in(messages) }
    }

    package func made(from start: Swift.Int, to end: Swift.Int) -> Self {
        self.where { $0.at >= start && $0.at < end }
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
}

extension Delivery.Attempt.Record {
    package static func history(of messages: some SQL.Statement<Swift.String>) -> SQL.SelectOf<Self> {
        Self.all.of(messages).order { ($0.message, $0.number) }
    }

    package static func history(of messages: some SQL.Statement<Swift.String>, limit: Swift.Int) -> SQL.SelectOf<Self> {
        history(of: messages).limit(limit)
    }
}
