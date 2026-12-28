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
import HTTP_Server_Command
import HTTP_Server_Socket
import ISO_9075_3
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
        var address = HTTP.Server.Address()
        var migrating = false

        public init() {}
    }
}

extension Delivery.Server.Command {
    public static let variable = "DELIVERY_DATABASE_URI"

    public static let addon = "POSTGRESQL_ADDON_URI"

    public static let secret = "DELIVERY_ACCOUNTS_SECRET"

    static let variables = [variable, addon]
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
                The server migrates its database on start; with --migrate it does only that, sends nothing and needs no secret. \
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
            Command::Command.Flag(\.migrating, name: .long(.literal("migrate")), help: .init(abstract: "Migrate the PostgreSQL database and stop: nothing is served or sent."))
            Command::Command.Group(\.address, schema: HTTP.Server.Address.schema)
        }
    }

    public mutating func run() async throws(Failure) {
        let secret = Environment.Name(rawValue: Self.secret).flatMap { Environment.read.nonempty($0) }
        let served: Delivery.Server.Served
        var logging: SQL.Observation.Subscription?
        let configuration: PostgreSQL.Configuration?
        do throws(PostgreSQL.Configuration.Source.Error) {
            configuration = try PostgreSQL.Configuration(given: database, variables: Self.variables)
        } catch {
            switch error.source {
            case .given: throw .unreadable("--database")
            case .variable(let name): throw .unreadable(name)
            }
        }
        if migrating {
            guard let configuration else { throw .missing(Self.variables.joined(separator: " or ")) }
            return try await Self.migrate(configuration)
        }
        if let configuration {
            guard let secret else { throw .missing(Self.secret) }
            let database: PostgreSQL.Database
            do throws(PostgreSQL.Error) {
                database = try PostgreSQL.Database(configuration: configuration)
            } catch {
                throw .unserved("the database could not be opened: \(error.kind)")
            }
            logging = database.log(over: .init()) { line in print(line) }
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
            try await served.responder.serve(host: address.bind, port: address.port, beside: [{ await served.work(on: Swift.ContinuousClock()) }, { await served.purge(on: Swift.ContinuousClock()) }])
        } catch .unbound(_, _, let reason) {
            throw .unserved(address.refusal(of: "delivery-server", reason: reason))
        } catch {
            throw .unserved("delivery-server stopped: \(error)")
        }
    }
}

extension Delivery.Server.Command {
    static func migrate(_ configuration: PostgreSQL.Configuration) async throws(Failure) {
        let database: PostgreSQL.Database
        do throws(PostgreSQL.Error) {
            database = try PostgreSQL.Database(configuration: configuration)
        } catch {
            throw .unserved("the database could not be opened: \(error.kind)")
        }
        try await Delivery.Server.Served.migrate(database)
    }

    static func served(over database: some ISO.`9075`.`3`.Database, secret: Swift.String) async throws(Failure) -> Delivery.Server.Served {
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
            now: { Time.Instant.realtime().floored(to: Time.Second.self) },
            make: {
                var generator = Swift.SystemRandomNumberGenerator()
                return Secret.Token(Secret(using: &generator))
            },
            name: { .random() }
        )
    }
}
