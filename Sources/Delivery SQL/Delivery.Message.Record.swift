public import Byte
public import Cardinal
public import Delivery
public import IETF_RFC_3986
public import IETF_RFC_9110
public import Lease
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
            lease = Lease.free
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

extension Delivery.Message.Record: Lease.Attempted {
    public typealias Attempt = Delivery.Attempt.Record

    public static var expiry: KeyPath<Definition, SQL.Columns.Stored<Self, Lease.Stamp>> { \.lease }

    public static var limit: KeyPath<Definition, SQL.Columns.Stored<Self, Cardinal>> { \.attempts }

    public static var scheduled: KeyPath<Definition, SQL.Columns.Stored<Self, Lease.Stamp>> { \.due }
}

extension Delivery.Message.Record.Definition {
    package var open: some SQL.Query.Expression<Swift.Bool> { cancelled.is(nil) && !concluded }

    package func ended(by moment: Time.Instant) -> some SQL.Query.Expression<Swift.Bool> {
        attempted.where { $0.last && $0.at <= Delivery.Stamp(moment) }.exists() || (!concluded && cancelled <= Delivery.Stamp?.some(Delivery.Stamp(moment)))
    }

    package var latest: some SQL.Query.Expression<Delivery.Stamp?> { attempted.select { $0.at.max() } }
}

extension SQL.Where where From == Delivery.Message.Record {
    package func of(_ id: Delivery.Message.ID) -> Self {
        self.where { $0.id.eq(id.text) }
    }

    package func of(_ owner: Delivery.Owner) -> Self {
        self.where { $0.owner.eq(owner.name) }
    }

    package func apart(from origins: [Delivery.Destination.Origin]) -> Self {
        origins.reduce(self) { kept, origin in
            kept.where {
                let address = SQL.Expression("\($0.destination)", as: Swift.String.self)
                let length = origin.text.count
                !(address.substr(1, length).lower().eq(origin.text) && address.substr(length + 1, 1).in(["", "/", "?", "#"]))
            }
        }
    }

    package func open() -> Self {
        self.where { $0.open }
    }

    package func cancel(at moment: Time.Instant) -> SQL.UpdateOf<From> {
        update { $0.cancelled = #bind(moment) }
    }

    package func ended(by moment: Time.Instant) -> Self {
        self.where { $0.ended(by: moment) }
    }

    package func failed() -> Self {
        self.where { $0.cancelled.is(nil) && $0.attempted.where { $0.last && $0.refused }.exists() }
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
    package static func expire(by moment: Time.Instant, limit: Cardinal) -> SQL.UpdateOf<Self> {
        let first = Self.all.ended(by: moment).order { $0.id }.limit(Swift.Int(clamping: limit)).select { $0.id }
        return Self.where { $0.id.in(first) }.ended(by: moment).withdraw()
    }

    package static func failures(of owner: Delivery.Owner, after last: Delivery.Message.ID?, limit: Cardinal) -> SQL.SelectOf<Self> {
        Self.all.of(owner).failed().after(last, of: owner).order { ($0.latest.desc(), $0.id.desc()) }
            .limit(Swift.Int(clamping: limit))
    }
}

extension Delivery.Message.Record: Swift.Hashable {}
