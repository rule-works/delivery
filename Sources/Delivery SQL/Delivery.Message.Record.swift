public import Byte
public import Cardinal
public import Delivery
public import IETF_RFC_3986
public import IETF_RFC_9110
public import SQL
import SQL_Macros
public import Time

extension Delivery.Message {
    @Table("messages")
    public struct Record: SQL::SQL.Table, Swift.Equatable, Swift.Sendable {
        public let id: Swift.String
        public let owner: Swift.String
        public let destination: IETF.RFC.`3986`.URI
        @Column(as: IETF.RFC.`9110`.Method.RawRepresentation.self)
        public let method: IETF.RFC.`9110`.Method
        public let headers: IETF.RFC.`9110`.Message.Headers
        public let body: [Byte]
        @Column(as: Time.Instant.Offset<Time.Epoch.Unix, Time.Second>.self)
        public let due: Time.Instant
        public let attempts: Cardinal
        @Column(as: Time.Instant.Offset<Time.Epoch.Unix, Time.Second>.self)
        public let accepted: Time.Instant
        @Column(as: Time.Instant.Offset<Time.Epoch.Unix, Time.Second>?.self)
        public let cancelled: Time.Instant?
        @Column(as: Time.Instant.Offset<Time.Epoch.Unix, Time.Second>.self)
        public let lease: Time.Instant

        package init(_ message: Delivery.Message, of owner: Delivery.Owner) {
            id = message.id.text
            self.owner = owner.name
            destination = message.destination.uri
            method = message.method
            headers = message.headers
            body = message.body
            due = message.due
            attempts = message.limit
            accepted = message.accepted
            cancelled = message.cancelled
            lease = Self.free
        }
    }
}

extension Delivery.Message {
    package init(_ record: Record) {
        self.init(
            id: .init(record.id),
            destination: .init(kept: record.destination),
            method: record.method,
            headers: record.headers,
            body: record.body,
            due: record.due,
            limit: record.attempts,
            accepted: record.accepted,
            cancelled: record.cancelled
        )
    }
}

extension Delivery.Message.Record.Definition {
    package var made: SQL.Where<Delivery.Attempt.Record> { Delivery.Attempt.Record.where { $0.message.eq(id) } }

    package var number: some SQL.Query.Expression<Cardinal> { SQL.Expression("(\(made.count() + 1))", as: Cardinal.self) }

    package var open: some SQL.Query.Expression<Swift.Bool> { cancelled.is(nil) && !made.where { $0.last }.exists() }

    package var next: some SQL.Query.Expression<Delivery.Stamp> { made.select { $0.next.max() } ?? due }

    package var latest: some SQL.Query.Expression<Delivery.Stamp?> { made.select { $0.at.max() } }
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

    package func free(at now: Time.Instant) -> Self {
        self.where { $0.lease <= Delivery.Stamp(now) }
    }

    package func due(at now: Time.Instant) -> Self {
        open().free(at: now).where { $0.next <= Delivery.Stamp(now) }
    }

    package func cancel(at moment: Time.Instant) -> SQL.UpdateOf<From> {
        update { $0.cancelled = #bind(moment) }
    }

    package func lease(until moment: Time.Instant) -> SQL.UpdateOf<From> {
        update { $0.lease = #bind(moment) }
    }

    package func failed() -> Self {
        self.where { $0.cancelled.is(nil) && $0.made.where { $0.last && $0.refused }.exists() }
    }

    package func after(_ last: Delivery.Message.ID?, of owner: Delivery.Owner) -> Self {
        self.where {
            if let last {
                let at = Delivery.Message.Record.all.of(last).of(owner).failed().select { $0.latest }
                $0.latest <= at && ($0.latest < at || $0.id < last.text)
            }
        }
    }
}

extension Delivery.Message.Record {
    package static let free = Time.Instant(secondsSinceUnixEpoch: 0)

    package static func leasing(at now: Time.Instant, until: Time.Instant, limit: Cardinal) -> SQL.UpdateOf<Self> {
        let due = Self.all.due(at: now).order { ($0.due, $0.id) }.limit(Swift.Int(clamping: limit)).select { $0.id }
        return Self.all.free(at: now).where { $0.id.in(due) }.lease(until: until)
    }

    package static func failures(of owner: Delivery.Owner, after last: Delivery.Message.ID?, limit: Cardinal) -> SQL.SelectOf<Self> {
        Self.all.of(owner).failed().after(last, of: owner).order { ($0.latest.desc(), $0.id.desc()) }.limit(Swift.Int(clamping: limit))
    }

    package static func numbered(_ ids: [Swift.String]) -> some SQL.Statement<(Delivery.Message.Record, Cardinal)> {
        Self.where { $0.id.in(ids) }.order { ($0.due, $0.id) }.select { ($0, $0.number) }
    }
}

extension Delivery.Message.Record: Swift.Hashable {}
