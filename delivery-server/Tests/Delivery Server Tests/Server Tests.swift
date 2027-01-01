import Byte
import Cardinal
import Clock_Concurrency
import Delivery
import Delivery_API
import Domain_Name_System
import File_System
import HTTP
import HTTP_Client
import HTTP_Client_Public
import HTTP_Router
import HTTP_Router_Interface
import HTTP_Server
import HTTP_Server_Socket
import IETF_RFC_1035
import IETF_RFC_9110
import IP_Address
import Path
import PostgreSQL
import PostgreSQL_SQL
import SQL
import SQLite
import SQLite_SQL
import Secret
import Standard_Library_Extensions_Test_Support
import Synchronization
import Testing
import Time
import Upstash
import Upstash_QStash

@testable import Delivery_Server

struct World {
    struct Stub: DNS.Resolver.`Protocol` {
        struct Unknown: Swift.Error {}

        func resolve(_ query: DNS.Query) async throws(Unknown) -> [IP.Address] {
            guard query.name.name.lowercased() == "example.com" else { throw Unknown() }
            return [.v4(IETF.RFC.`791`.IPv4.Address(Byte(bitPattern: 93), Byte(bitPattern: 184), Byte(bitPattern: 215), Byte(bitPattern: 14)))]
        }
    }

    final class Sent: Swift.Sendable {
        // SAFETY: a Mutex, not an actor: it guards only short reads and writes from synchronous closures, none across an await.
        let requests = Mutex<[IETF.RFC.`9110`.Message.Request<[Byte]>]>([])
    }

    static let moment = Time.Instant(secondsSinceUnixEpoch: 86_400 * 20_000 + 50)

    static let day = Time.Instant(secondsSinceUnixEpoch: 86_400 * 20_000)

    static let secret = "shared"

    let served: Delivery.Server.Served
    let sent: Sent
    let arrivals: AsyncStream<Void>

    var seller: Delivery.Accounts {
        let served = served
        return Delivery.Accounts(sending: { (request: HTTP.Router.Request) async throws(Never) -> HTTP.Router.Response in
            var request = request
            request.headers.append(HTTP.Field(name: .init(unchecked: "Authorization"), value: .init(unchecked: "Bearer \(Self.secret)")))
            return await Delivery.Server.Served.answer(served, request)
        })
    }
}

@Suite(.hang)
struct `Server Tests` {
    static func world(database: SQLite.Database? = nil) async throws -> World {
        let (arrivals, arrived) = AsyncStream<Void>.makeStream()
        let sent = World.Sent()
        // SAFETY: a Mutex, not an actor: it guards only short reads and writes from synchronous closures, none across an await.
        let made = Mutex(0)
        // SAFETY: a Mutex, not an actor: it guards only short reads and writes from synchronous closures, none across an await.
        let named = Mutex(0)
        let served = try await Delivery.Server.Served(
            database: try database ?? SQLite.Database(),
            secret: .init(World.secret),
            client: HTTP.Client.Public(
                connect: { _ in
                    .answered { request in
                        sent.requests.withLock { $0.append(request) }
                        arrived.yield()
                        return IETF.RFC.`9110`.Message.Response(status: .ok)
                    }
                },
                resolver: World.Stub(),
                redirects: 0,
                size: 0,
                media: []
            ),
            now: { World.moment },
            make: {
                made.withLock {
                    $0 += 1
                    return .init("made_of_at_least_32_characters_\($0)")
                }
            },
            name: {
                named.withLock {
                    $0 += 1
                    return .init("msg_\($0)")
                }
            }
        )
        return World(served: served, sent: sent, arrivals: arrivals)
    }

    static func text(of file: File.Path) throws -> Swift.String {
        try File(file).read.full { view in
            var bytes = [Swift.UInt8]()
            for index in view.indices { bytes.append(view[index].bitPattern) }
            return Swift.String(decoding: bytes, as: Swift.UTF8.self)
        }
    }

    static func send(
        _ world: World,
        _ method: HTTP.Method,
        _ target: Swift.String,
        bearer: Swift.String? = nil,
        headers: [HTTP.Field] = [],
        body: Swift.String? = nil
    ) async throws -> HTTP.Router.Response {
        var request = HTTP.Router.Request(method: method, target: try HTTP.Target(target), content: body.map { Swift.Array($0.utf8).map { Byte(bitPattern: $0) } })
        if let bearer {
            request.headers.append(HTTP.Field(name: .init(unchecked: "Authorization"), value: .init(unchecked: "Bearer \(bearer)")))
        }
        for field in headers { request.headers.append(field) }
        return await Delivery.Server.Served.answer(world.served, request)
    }

    @Test
    func `the health check answers, a path neither API routes is not found, and neither API answers without its bearer token`() async throws {
        let world = try await Self.world()
        #expect(try await Self.send(world, .get, "/health").status == .ok)
        #expect(try await Self.send(world, .get, "/").status == .notFound)
        #expect(try await Self.send(world, .get, "/v2/keys").status == .unauthorized)
        #expect(try await Self.send(world, .get, "/v2/keys", bearer: World.secret).status == .unauthorized)
        #expect(try await Self.send(world, .post, "/accounts/acct_1").status == .unauthorized)
        #expect(try await Self.send(world, .post, "/accounts/acct_1", bearer: "other").status == .unauthorized)
        #expect(try await Self.send(world, .post, "/v2/accounts/acct_1", bearer: World.secret).status == .notFound)
    }

    @Test
    func `an account opened through the accounts API publishes with its token, a pass sends the message signed, and its usage reads one attempt`() async throws {
        let world = try await Self.world()
        let owner = Delivery.Owner("acct_1")
        let credentials = try await world.seller.open(owner: owner, allowance: nil)
        let published = try await Self.send(world, .post, "/v2/publish/https://example.com/hook?a=b", bearer: credentials.token.text, body: "hello")
        #expect(published.status == .ok)
        #expect(published.content == Swift.Array(#"{"messageId":"msg_1"}"#.utf8).map { Byte(bitPattern: $0) })
        #expect(try await Self.send(world, .post, "/v2/publish/https://example.com/hook", bearer: credentials.signing.current.text, body: "hello").status == .unauthorized)

        #expect(try await world.served.dispatch.pass(limit: 10).count == 1)
        let request = try #require(world.sent.requests.withLock { $0.first })
        #expect(world.sent.requests.withLock { $0.count } == 1)
        #expect(request.content == Swift.Array("hello".utf8).map { Byte(bitPattern: $0) })
        let claims = try Upstash.QStash.Signature.claims(
            destination: "https://example.com/hook?a=b",
            body: Swift.Array("hello".utf8).map { Byte(bitPattern: $0) },
            moment: World.moment.seconds,
            id: "msg_1.1"
        )
        let token = try #require(Upstash.QStash.Signature(claims, key: .init(rawValue: credentials.signing.current.text))).token
        let signed = request.headers[.init(unchecked: "Upstash-Signature")].map(\.description) == [token]
        #expect(signed)
        #expect(request.headers[.init(unchecked: "Upstash-Message-Id")].map(\.description) == ["msg_1"])

        #expect(try await world.seller.usage(owner: owner, from: World.day, to: World.day + .seconds(86_400)) == Delivery.Usage(attempts: 1))
        let renewed = try await world.seller.renew(owner: owner)
        #expect(try await Self.send(world, .get, "/v2/keys", bearer: credentials.token.text).status == .unauthorized)
        #expect(try await Self.send(world, .get, "/v2/keys", bearer: renewed.token.text).status == .ok)
    }

    @Test
    func `a publish with the SDK's telemetry headers leaves none of them in the database, its log or the delivery`() async throws {
        let directory = try File.Path.Temporary.unique(prefix: "delivery-telemetry-")
        try File.Directory(directory).create.recursive()
        defer {
            do throws(File.System.Delete.Error) {
                try File.Directory(directory).delete.recursive()
            } catch {
                Issue.record("the database's directory was not deleted: \(error)")
            }
        }
        let store = directory / "delivery.sqlite"
        let database = try SQLite.Database(path: try Path::Path(validating: store.description))
        // SAFETY: a Mutex, not an actor: it guards only short reads and writes from synchronous closures, none across an await.
        let lines = Mutex<[Swift.String]>([])
        let logging = database.log(over: .init(rows: 0, duration: .zero), database: "delivery") { line in lines.withLock { $0.append(line) } }
        defer { logging.cancel() }
        let world = try await Self.world(database: database)
        let credentials = try await world.seller.open(owner: .init("acct_1"), allowance: nil)
        let headers = [
            ("Upstash-Telemetry-Sdk", "telemetry-sdk"),
            ("Upstash-Telemetry-Runtime", "telemetry-runtime"),
            ("Upstash-Telemetry-Platform", "telemetry-platform"),
            ("Upstash-Forward-X-Kept", "kept-by-the-law"),
        ].map { HTTP.Field(name: .init(unchecked: $0.0), value: .init(unchecked: $0.1)) }
        let published = try await Self.send(world, .post, "/v2/publish/https://example.com/hook", bearer: credentials.token.text, headers: headers, body: "hello")
        #expect(published.status == .ok)
        #expect(try await world.served.dispatch.pass(limit: 10).count == 1)

        var stored = try Self.text(of: store)
        let journal = directory / "delivery.sqlite-wal"
        if File(journal).stat.exists { stored += try Self.text(of: journal) }
        #expect(stored.contains("kept-by-the-law"))
        #expect(!stored.lowercased().contains("telemetry"))

        let logged = lines.withLock { $0.joined(separator: "\n") }
        #expect(logged.contains(#""messages""#))
        #expect(!logged.lowercased().contains("telemetry"))

        let request = try #require(world.sent.requests.withLock { $0.first })
        let delivered = request.headers.map { "\($0.name.description): \($0.value.text)" }.joined(separator: "\n")
        #expect(delivered.contains("kept-by-the-law"))
        #expect(!delivered.lowercased().contains("telemetry"))
    }

    @Test
    func `the worker sends a due message without being asked, and stops when it is cancelled`() async throws {
        let world = try await Self.world()
        let owner = Delivery.Owner("acct_1")
        let credentials = try await world.seller.open(owner: owner, allowance: nil)
        #expect(try await Self.send(world, .post, "/v2/publish/https://example.com/hook", bearer: credentials.token.text, body: "hello").status == .ok)
        let served = world.served
        let worker = Task { await served.work(every: .milliseconds(1), on: Clock.Test()) }
        for await _ in world.arrivals { break }
        worker.cancel()
        await worker.value
        #expect(world.sent.requests.withLock { $0.count } == 1)
        #expect(try await world.served.dispatch.pass(limit: 10).isEmpty)
    }

    @Test
    func `a message's name is 18 random bytes as text, and never the same twice`() {
        let names = [Delivery.Message.ID.random().text, Delivery.Message.ID.random().text]
        #expect(names[0] != names[1])
        #expect(names.allSatisfy { $0.hasPrefix("msg_") && $0.count == 28 })
    }

    @Test
    func `the log shows no destination of a publish, which can hold a secret, and every other path as it is`() {
        let published = HTTP.Server.Event.answered(method: "POST", path: "/v2/publish/https://example.com/hooks/hidden", status: 200, after: .zero)
        #expect(Delivery.Server.Served.redaction.redacted(published) == .answered(method: "POST", path: "/v2/publish/<redacted>", status: 200, after: .zero))
        let read = HTTP.Server.Event.answered(method: "GET", path: "/v2/messages/msg_1", status: 200, after: .zero)
        #expect(Delivery.Server.Served.redaction.redacted(read) == read)
    }

    @Test
    func `without a database address there is no PostgreSQL configuration`() throws {
        let variables = Delivery.Server.Command.variables
        #expect(try PostgreSQL.Configuration(given: nil, variables: variables, environment: [Delivery.Server.Command.addon: ""]) == nil)
        for variable in [Delivery.Server.Command.variable, Delivery.Server.Command.addon] {
            let named = [variable: "postgres://user@db.example/delivery"]
            #expect(try PostgreSQL.Configuration(given: nil, variables: variables, environment: named)?.tls.mode == .required)
        }
        let given = try PostgreSQL.Configuration(given: "postgres://user@db.example/delivery", variables: variables, environment: [:])
        #expect(given?.tls.mode == .disabled)
    }

    @Test
    func `an empty --database is refused by the option's name`() async {
        var command = Delivery.Server.Command()
        command.database = ""
        await #expect(throws: Delivery.Server.Failure.unreadable("--database")) { try await command.run() }
    }
}
