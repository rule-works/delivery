import Byte
import Cardinal
public import Delivery
import IETF_RFC_3986
import IETF_RFC_4648
public import SQL
import SQL_Macros
import Time

extension Delivery.Message {
    @Table("messages")
    public struct Record: SQL::SQL.Table, Swift.Equatable, Swift.Sendable {
        public let id: Swift.String
        public let owner: Swift.String
        public let destination: Swift.String
        public let method: Swift.String
        public let headers: Swift.String
        public let body: Swift.String
        public let due: Swift.Int
        public let attempts: Swift.Int
        public let accepted: Swift.Int
        public let cancelled: Swift.Int?
        public let lease: Swift.Int

        package init(_ message: Delivery.Message, of owner: Delivery.Owner) {
            id = message.id.text
            self.owner = owner.name
            destination = message.destination.uri.value
            method = message.method.rawValue
            headers = message.headers.map { "\($0.name): \($0.value)" }.joined(separator: "\n")
            body = Swift.String.base64(message.body)
            due = Swift.Int(message.due.seconds)
            attempts = Swift.Int(clamping: message.limit)
            accepted = Swift.Int(message.accepted.seconds)
            cancelled = message.cancelled.map { Swift.Int($0.seconds) }
            lease = 0
        }
    }
}

extension Delivery.Message {
    package init(_ record: Record) {
        self.init(
            id: .init(record.id),
            destination: .init(kept: record.destination),
            method: Delivery.Method(rawValue: record.method) ?? .post,
            headers: record.headers.split(separator: "\n").map { line in
                let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
                let value = parts.count > 1 ? parts[1].drop { $0 == " " } : ""
                return Delivery.Header(name: Swift.String(parts[0]), value: Swift.String(value))
            },
            body: [Byte](base64Encoded: record.body) ?? [],
            due: .init(secondsSinceUnixEpoch: Swift.Int64(record.due)),
            limit: Cardinal(Swift.UInt(clamping: record.attempts)),
            accepted: .init(secondsSinceUnixEpoch: Swift.Int64(record.accepted)),
            cancelled: record.cancelled.map { .init(secondsSinceUnixEpoch: Swift.Int64($0)) }
        )
    }
}

extension Delivery.Message.Record.Definition {
    package var made: SQL.Where<Delivery.Attempt.Record> { Delivery.Attempt.Record.where { $0.message.eq(id) } }

    package var number: some SQL.Query.Expression<Swift.Int> { made.count() + 1 }

    package var open: some SQL.Query.Expression<Swift.Bool> { cancelled.is(nil) && !made.where { $0.last }.exists() }

    package var next: some SQL.Query.Expression<Swift.Int> { made.select { $0.next.max() } ?? due }

    package var latest: some SQL.Query.Expression<Swift.Int?> { made.select { $0.at.max() } }
}

extension SQL.Where where From == Delivery.Message.Record {
    package func of(_ id: Delivery.Message.ID) -> Self {
        self.where { $0.id.eq(id.text) }
    }

    package func of(_ owner: Delivery.Owner) -> Self {
        self.where { $0.owner.eq(owner.name) }
    }

    package func open() -> Self {
        self.where { $0.open }
    }

    package func free(at now: Swift.Int) -> Self {
        self.where { $0.lease <= now }
    }

    package func due(at now: Swift.Int) -> Self {
        open().free(at: now).where { $0.next <= now }
    }

    package func cancel(at moment: Swift.Int) -> SQL.UpdateOf<From> {
        update { $0.cancelled = #bind(moment) }
    }

    package func lease(until moment: Swift.Int) -> SQL.UpdateOf<From> {
        update { $0.lease = #bind(moment) }
    }

    package func failed() -> Self {
        self.where { $0.made.where { $0.last && $0.refused }.exists() }
    }
}

extension Delivery.Message.Record {
    package static func leasing(at now: Swift.Int, until: Swift.Int, limit: Swift.Int) -> SQL.UpdateOf<Self> {
        let due = Self.all.due(at: now).order { ($0.due, $0.id) }.limit(limit).select { $0.id }
        return Self.all.free(at: now).where { $0.id.in(due) }.lease(until: until)
    }

    package static func failures(of owner: Delivery.Owner, limit: Swift.Int, skip: Swift.Int) -> SQL.SelectOf<Self> {
        Self.all.of(owner).failed().order { ($0.latest.desc(), $0.id.desc()) }.limit(limit).offset(skip)
    }

    package static func page(of owner: Delivery.Owner, limit: Swift.Int, skip: Swift.Int) -> some SQL.Statement<Swift.String> {
        failures(of: owner, limit: limit, skip: skip).select { $0.id }
    }

    package static func attempted(_ messages: some SQL.Statement<Swift.String>) -> some SQL.Statement<Swift.Int?> {
        Self.where { $0.id.in(messages) }.select { $0.attempts.sum() }
    }

    package static func numbered(_ ids: [Swift.String]) -> some SQL.Statement<(Delivery.Message.Record, Swift.Int)> {
        Self.where { $0.id.in(ids) }.order { ($0.due, $0.id) }.select { ($0, $0.number) }
    }
}
