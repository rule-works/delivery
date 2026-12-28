public import Byte
public import Cardinal
public import Clock_Concurrency
public import Delivery
import Delivery_API
import Delivery_Dispatch
import Delivery_HTTP_Client
import Delivery_QStash
import Delivery_Store
public import HTTP
public import HTTP_Client
public import HTTP_Client_Public
import HTTP_Router
public import HTTP_Server
public import HTTP_Server_Socket
public import IETF_RFC_9110
public import ISO_9075_3
import SQL
import SQL_Migrations
public import Secret
public import Time
import Upstash
import Upstash_QStash

extension Delivery.Server {
    public struct Served: Swift.Sendable {
        public let accounts: Delivery.Accounts
        public let dispatch: Delivery.Dispatch
        public let queue: Delivery.Queue
        public let health: HTTP.Server.Health
        let publishing: @Sendable (HTTP.Router.Request) async -> HTTP.Router.Response
        let selling: @Sendable (HTTP.Router.Request) async -> HTTP.Router.Response
    }
}

extension Delivery.Server.Served {
    public init<Database: ISO.`9075`.`3`.Database>(
        database: Database,
        secret: Secret.Token,
        client: HTTP.Client.Public,
        now: @escaping @Sendable () -> Time.Instant,
        make: @escaping @Sendable () throws(Delivery.Refusal) -> Secret.Token,
        name: @escaping @Sendable () throws(Delivery.Refusal) -> Delivery.Message.ID
    ) async throws(Delivery.Server.Failure) {
        try await Self.migrate(database)
        let accounts = Delivery.Accounts(database, now: now, secret: make)
        let admission = Delivery.Admission(database)
        let queue = Delivery.Queue(database, now: now)
        let sender = Delivery.Sender(over: client, signing: Upstash.QStash.Signature.signing(over: admission, now: now))
        self.init(
            accounts: accounts,
            dispatch: Delivery.Dispatch(queue: queue, sender: sender),
            queue: queue,
            health: HTTP.Server.Health([HTTP.Server.Probe { await database.reachable }]),
            publishing: Upstash.QStash.API.answer(over: admission, messages: { owner in Delivery.Messages(database, owner: owner, now: now, name: name) }, now: now),
            selling: Delivery.Accounts.answer(over: accounts, secret: secret)
        )
    }
}

extension Delivery.Server.Served {
    static func migrate<Database: ISO.`9075`.`3`.Database>(_ database: Database) async throws(Delivery.Server.Failure) {
        do throws(SQL.Migrator<Database>.Error) {
            try await Delivery.Store.install(Delivery.Store(database))
        } catch {
            throw .unserved("the database could not be migrated: \(error)")
        }
    }
}

extension Delivery.Server.Served {
    public static let limit = 1 << 20

    static let redaction = HTTP.Server.Redaction(prefixes: ["/v2/publish/"])

    public static func answer(_ served: Self, _ request: IETF.RFC.`9110`.Message.Request<[Byte]>) async -> IETF.RFC.`9110`.Message.Response<[Byte]> {
        if let healthy = await served.health.answer(request) { return healthy }
        do throws(HTTP.Router.Error) {
            switch try HTTP.route(Delivery.Server.Route.self, request) {
            case .publishing: return await served.publishing(request)
            case .selling: return await served.selling(request)
            }
        } catch {
            return await served.publishing(request)
        }
    }

    public var responder: HTTP.Server.Responder {
        let served = self
        return HTTP.Server.Responder(
            limit: { _ in Self.limit },
            log: { event in HTTP.Server.Responder.stderr(Self.redaction.redacted(event)) },
            answer: { request in await Self.answer(served, request) }
        )
    }

    /// Deletes what the retention time is over for, again at once while a round is full.
    public func purge(limit: Cardinal = 500, every interval: Swift.Duration = .seconds(3600), on clock: some Clock.`Protocol`<Swift.Duration>) async {
        await clock.run(every: interval) {
            do throws(Delivery.Refusal) {
                return try await queue.purge(limit: limit) >= limit
            } catch {
                return false
            }
        }
    }

    public func work(limit: Cardinal = 16, every interval: Swift.Duration = .seconds(1), on clock: some Clock.`Protocol`<Swift.Duration>) async {
        await clock.run(every: interval) {
            do throws(Delivery.Refusal) {
                return Cardinal(Swift.UInt(try await dispatch.pass(limit: limit).count)) >= limit
            } catch {
                return false
            }
        }
    }
}
