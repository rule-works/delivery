public import Command
public import Delivery
import Domain_Name_System
import Domain_Name_System_ISO_9945
import Environment
import HTTP
import HTTP_Client
import HTTP_Client_Network
import HTTP_Client_Public
import HTTP_Server
import HTTP_Server_Hummingbird
import IETF_RFC_3986
import IETF_RFC_791
import ISO_9075_Call_Level_Interface
import ISO_9945_Kernel_Time
import Path
import PostgreSQL
import PostgreSQL_SQL
import SQL
import SQLite
import SQLite_SQL
import Secret
import Time

extension Delivery.Server {
    public struct Command: Swift.Sendable {
        var database: Swift.String?
        var local: Path::Path?
        var bind: IETF.RFC.`3986`.URI.Host = .ipv4(.loopback)
        var port: IETF.RFC.`3986`.URI.Port = 8080

        public init() {}
    }
}

extension Delivery.Server.Command {
    public static let variable = "DELIVERY_DATABASE_URI"

    public static let addon = "POSTGRESQL_ADDON_URI"

    public static let secret = "DELIVERY_ACCOUNTS_SECRET"
}

extension Delivery.Server.Command: Command::Command.`Protocol` {
    public typealias Failure = Delivery.Server.Failure

    public static var configuration: Command::Command.Configuration {
        .init(
            name: "delivery-server",
            abstract: "Serve the QStash API and the accounts API over one database, and deliver the messages that are due.",
            discussion: """
                Requests under /v2/ are answered as Upstash QStash answers them, for the account that holds the \
                request's bearer token. Requests under /accounts/ open an account, renew its token and read its \
                usage; they are answered only with the bearer token in DELIVERY_ACCOUNTS_SECRET, and with 401 \
                without it. GET /health answers 200 while the database can be read and 503 when it cannot. \
                One worker in the process sends the messages that are due, each attempt signed with its owner's key. \
                The database is the PostgreSQL database given with --database. Without it, it is read from \
                DELIVERY_DATABASE_URI, else from POSTGRESQL_ADDON_URI, with sslmode=require unless the address names \
                a mode of its own. With a PostgreSQL database DELIVERY_ACCOUNTS_SECRET must be set. \
                Without a database address the server keeps everything in SQLite: in the file given with --local, \
                else in memory, where it is lost when the process ends. \
                The server migrates its database on start. \
                The words of DELIVERY_FLAGS are read as more arguments, after those given.
                """
        )
    }

    public static var schema: Command::Command.Schema.Definition<Self> {
        .init {
            Command::Command.Option(
                \.database,
                name: .long(.literal("database")),
                placeholder: "postgres://user@host/delivery",
                help: .init(abstract: "The database (default: DELIVERY_DATABASE_URI, else POSTGRESQL_ADDON_URI).")
            )
            Command::Command.Option(
                \.local,
                name: .long(.literal("local")),
                placeholder: "file",
                help: .init(abstract: "The SQLite file to keep everything in when no database address is given (default: in memory).")
            ) { text throws(Command::Command.Error) in
                do throws(Path::Path.Error) { return try Path::Path(validating: text) } catch { throw .validationFailed(reason: "\(text) is not a path") }
            }
            Command::Command.Option(
                \.bind,
                name: .long(.literal("bind")),
                placeholder: "address",
                help: .init(abstract: "The address to listen on (default: 127.0.0.1).")
            ) { text throws(Command::Command.Error) in
                do throws(IETF.RFC.`3986`.URI.Host.Error) { return try .init(text) } catch { throw .validationFailed(reason: "\(text) is not a host") }
            }
            Command::Command.Option(
                \.port,
                name: .long(.literal("port")),
                placeholder: "port",
                help: .init(abstract: "The port to listen on (default: PORT, else 8080)."),
                environment: "PORT"
            ) { text throws(Command::Command.Error) in
                guard let port = Swift.UInt16(text) else { throw .validationFailed(reason: "\(text) is not a port") }
                return .init(port)
            }
        }
    }

    public mutating func run() async throws(Failure) {
        let secret = Environment.Name(rawValue: Self.secret).flatMap { Environment.read.nonempty($0) }
        let served: Delivery.Server.Served
        var logging: SQL.Observation.Subscription?
        if let configuration = try Self.configuration(given: database, environment: [Environment.read(Self.variable), Environment.read(Self.addon)]) {
            guard let secret else { throw .missing(Self.secret) }
            let database: PostgreSQL.Database
            do throws(PostgreSQL.Error) {
                database = try PostgreSQL.Database(configuration: configuration)
            } catch {
                throw .unserved("the database could not be opened: \(error.kind)")
            }
            logging = database.log(over: PostgreSQL.Database.Bound()) { line in print(line) }
            served = try await Self.served(over: database, secret: secret)
        } else {
            let database: SQLite.Database
            do throws(SQLite.Error) {
                database = try SQLite.Database(path: local)
            } catch {
                throw .unserved("the SQLite database could not be opened: \(error)")
            }
            served = try await Self.served(over: database, secret: secret ?? "")
            print("delivery-server: no database address, so everything is kept in SQLite (\(local.map { "\($0)" } ?? "in memory, lost when the process ends"))")
            if secret == nil { print("delivery-server: \(Self.secret) is not set, so every request under /accounts/ is refused") }
        }
        defer { logging?.cancel() }
        do throws(HTTP.Server.Responder.Error) {
            try await served.responder.serve(host: bind, port: port, beside: [{ await served.work(on: Swift.ContinuousClock()) }])
        } catch .unbound(let host, let port, let reason) {
            throw .unserved("delivery-server could not run on \(host) port \(port): \(reason). If another server holds that port, stop it or pass --port <port>.")
        } catch {
            throw .unserved("delivery-server stopped: \(error)")
        }
    }
}

extension Delivery.Server.Command {
    static func served(over database: some ISO.`9075`.Database, secret: Swift.String) async throws(Failure) -> Delivery.Server.Served {
        try await Delivery.Server.Served(
            database: database,
            secret: Secret.Token(secret),
            client: HTTP.Client.Public(
                connect: { .network(at: $0, limit: 65_536, timeout: .seconds(30)) },
                resolver: DNS.Resolver.System(),
                redirects: 0,
                size: 0,
                media: []
            ),
            now: { Time.Instant(secondsSinceUnixEpoch: Time.Instant.realtime().seconds) },
            make: {
                var generator = Swift.SystemRandomNumberGenerator()
                return Secret.Token(Secret(using: &generator).encoded)
            },
            name: { .random() }
        )
    }

    static func configuration(given: Swift.String?, environment: [Swift.String?]) throws(Failure) -> PostgreSQL.Configuration? {
        do throws(PostgreSQL.Configuration.Error) {
            if let given { return try PostgreSQL.Configuration.first(of: [given]).configuration }
            return try PostgreSQL.Configuration.first(of: environment, defaultMode: .required).configuration
        } catch {
            if given == nil, error == .noAddress { return nil }
            throw .unreadable(given == nil ? "\(Self.variable) or \(Self.addon)" : "--database")
        }
    }
}
