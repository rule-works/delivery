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
import ISO_9075_Call_Level_Interface
import ISO_9945_Kernel_Time
import Path
import PostgreSQL
import PostgreSQL_SQL
import SQL
import SQLite
import SQLite_SQL
import Time

extension Delivery.Server {
    public struct Command: Swift.Sendable {
        var database: Swift.String?
        var local: Swift.String?
        var bind: Swift.String = "127.0.0.1"
        var port: Swift.String = "8080"

        public init() {}
    }
}

extension Delivery.Server.Command {
    public static let variable = "DELIVERY_DATABASE_URI"

    public static let addon = "POSTGRESQL_ADDON_URI"

    public static let secret = "DELIVERY_ACCOUNTS_SECRET"

    public static let extra = "DELIVERY_FLAGS"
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
            )
            Command::Command.Option(\.bind, name: .long(.literal("bind")), placeholder: "address", help: .init(abstract: "The address to listen on (default: 127.0.0.1)."))
            Command::Command.Option(\.port, name: .long(.literal("port")), placeholder: "port", help: .init(abstract: "The port to listen on (default: PORT, else 8080)."), environment: "PORT")
        }
    }

    public mutating func run() async throws(Failure) {
        let port = port.isEmpty ? "8080" : port
        guard let number = Swift.Int(port), let bound = Swift.UInt16(exactly: number) else { throw .unreadable("--port \(port)") }
        let host: IETF.RFC.`3986`.URI.Host
        do throws(IETF.RFC.`3986`.URI.Host.Error) {
            host = try IETF.RFC.`3986`.URI.Host(bind)
        } catch {
            throw .unreadable("--bind \(bind)")
        }
        let secret = Self.set(Self.secret)
        let configuration: PostgreSQL.Configuration?
        do throws(PostgreSQL.Configuration.Error) {
            configuration = try Self.configuration(given: database, environment: [Environment.read(Self.variable), Environment.read(Self.addon)])
        } catch {
            throw .unreadable(database == nil ? "\(Self.variable) or \(Self.addon)" : "--database")
        }
        let served: Delivery.Server.Served
        var logging: SQL.Observation.Subscription?
        if let configuration {
            guard let secret else { throw .missing(Self.secret) }
            let database: PostgreSQL.Database
            do throws(PostgreSQL.Error) {
                database = try PostgreSQL.Database(configuration: configuration)
            } catch {
                throw .unserved("the database could not be opened: \(error.kind)")
            }
            logging = database.log(over: PostgreSQL.Database.Bound()) { line in Self.note(line) }
            served = try await Self.served(over: database, secret: secret)
        } else {
            let database = try Self.sqlite(local)
            served = try await Self.served(over: database, secret: secret ?? "")
            Self.note("delivery-server: no database address, so everything is kept in SQLite (\(local ?? "in memory, lost when the process ends"))")
            if secret == nil { Self.note("delivery-server: \(Self.secret) is not set, so every request under /accounts/ is refused") }
        }
        let bind = bind
        let failure = await withTaskGroup(of: Failure?.self) { group in
            group.addTask {
                do throws(HTTP.Server.Responder.Error) {
                    try await served.responder.serve(host: host, port: IETF.RFC.`3986`.URI.Port(bound))
                    return nil
                } catch .unbound(_, _, let reason) {
                    return .unserved("delivery-server could not run on \(bind) port \(number): \(reason). If another server holds that port, stop it or pass --port <port>.")
                } catch {
                    return .unserved("delivery-server stopped: \(error)")
                }
            }
            group.addTask {
                await served.work(on: Swift.ContinuousClock())
                return nil
            }
            let first = await group.next().flatMap { $0 }
            group.cancelAll()
            return first
        }
        logging?.cancel()
        if let failure { throw failure }
    }
}

extension Delivery.Server.Command {
    static func served(over database: some ISO.`9075`.Database, secret: Swift.String) async throws(Failure) -> Delivery.Server.Served {
        try await Delivery.Server.Served(
            database: database,
            secret: secret,
            client: HTTP.Client.Public(
                connect: { .network(at: $0, limit: 65_536, timeout: .seconds(30)) },
                resolver: DNS.Resolver.System(),
                redirects: 0,
                size: 0,
                media: []
            ),
            now: { Time.Instant(secondsSinceUnixEpoch: Time.Instant.realtime().seconds) },
            make: { () throws(Delivery.Refusal) in try Delivery.Server.Secret.text() },
            name: { () throws(Delivery.Refusal) in try Delivery.Server.Secret.name() }
        )
    }

    static func sqlite(_ local: Swift.String?) throws(Failure) -> SQLite.Database {
        var file: Path::Path?
        if let local {
            do throws(Path::Path.Error) {
                file = try Path::Path(validating: local)
            } catch {
                throw .unreadable("--local \(local)")
            }
        }
        do throws(SQLite.Error) {
            if let file { return try SQLite.Database(path: file) }
            return try SQLite.Database()
        } catch {
            throw .unserved("the SQLite database could not be opened: \(error)")
        }
    }

    static func configuration(given: Swift.String?, environment: [Swift.String?]) throws(PostgreSQL.Configuration.Error) -> PostgreSQL.Configuration? {
        if let given { return try PostgreSQL.Configuration(Self.uri(given)) }
        for address in environment {
            if let address, !address.isEmpty { return try PostgreSQL.Configuration(Self.uri(address), defaultMode: .required) }
        }
        return nil
    }

    static func uri(_ text: Swift.String) throws(PostgreSQL.Configuration.Error) -> IETF.RFC.`3986`.URI {
        do throws(IETF.RFC.`3986`.Error) {
            return try IETF.RFC.`3986`.URI(text)
        } catch {
            throw .invalidURI(error)
        }
    }

    static func set(_ name: Swift.String) -> Swift.String? {
        Environment.read(name).flatMap { $0.isEmpty ? nil : $0 }
    }

    static func note(_ line: Swift.String) {
        print(line)
    }

    public static var arguments: [Swift.String] {
        Swift.Array(Swift.CommandLine.arguments.dropFirst()) + (Environment.read(Self.extra) ?? "").split(whereSeparator: \.isWhitespace).map(Swift.String.init)
    }
}
