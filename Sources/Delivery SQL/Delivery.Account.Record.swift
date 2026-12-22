public import Cardinal
public import Delivery
public import NIST_FIPS_180_4
public import SQL
import SQL_Macros
package import Secret
public import Time

extension Delivery.Account {
    @Table("accounts")
    public struct Record: SQL::SQL.Table, Swift.Equatable, Swift.Sendable {
        public let owner: Swift.String
        public let token: NIST.FIPS.`180`.`4`.Digest
        @Column(as: Delivery.Account.Signing.Key.RawRepresentation.self)
        public let current: Delivery.Account.Signing.Key
        @Column(as: Delivery.Account.Signing.Key.RawRepresentation.self)
        public let next: Delivery.Account.Signing.Key
        public let allowance: Cardinal?
        @Column(as: Time.Instant.Offset<Time.Epoch.Unix, Time.Second>.self)
        public let opened: Time.Instant

        package init(owner: Delivery.Owner, credentials: Delivery.Account.Credentials, allowance: Cardinal?, opened: Time.Instant) {
            self.owner = owner.name
            self.token = credentials.token.digest
            self.current = credentials.signing.current
            self.next = credentials.signing.next
            self.allowance = allowance
            self.opened = opened
        }
    }
}

extension Delivery.Account {
    package init(_ record: Record) {
        self.init(owner: .init(record.owner), signing: .init(current: record.current, next: record.next), allowance: record.allowance)
    }
}

extension SQL.Where where From == Delivery.Account.Record {
    package func of(_ owner: Delivery.Owner) -> Self {
        self.where { $0.owner.eq(owner.name) }
    }

    package func holding(_ token: Secret.Token) -> Self {
        self.where { $0.token.eq(token.digest) }
    }

    package func limit(to allowance: Cardinal?) -> SQL.UpdateOf<From> {
        update { $0.allowance = #bind(allowance) }
    }

    package func renew(_ token: Secret.Token) -> SQL.UpdateOf<From> {
        update { $0.token = #bind(token.digest) }
    }
}

extension Delivery.Account.Record: Swift.Hashable {}
