#if os(Linux) && !DEBUG
    import Byte
    import Cardinal
    import Delivery
    import Delivery_API
    import Delivery_Server
    import Delivery_Store
    import Domain_Name_System
    import Environment
    import File_System
    import HTTP
    import HTTP_Client
    import HTTP_Client_Public
    import HTTP_Router
    import HTTP_Router_Interface
    import IETF_RFC_9110
    import IP_Address
    import PostgreSQL
    import PostgreSQL_Fill
    import PostgreSQL_SQL
    import PostgreSQL_Test_Support
    import Secret
    import Standard_Library_Extensions_Test_Support
    import Testing
    import Time

    @Suite(
        .enabled(
            if: Environment.read("DELIVERY_GROWTH") != nil,
            "set POSTGRES_HOST and DELIVERY_GROWTH, and run in release, to measure the requests"
        ),
        .postgreSQL(setUp: []),
        .serialized,
        .hang
    )
    struct `Request Growth Tests` {
        actor Prepared {
            private let database: PostgreSQL.Database
            private let served: Delivery.Server.Served
            private var preparing: Task<Swift.String, Never>?
            private var taken = 1

            init(database: PostgreSQL.Database, served: Delivery.Server.Served) {
                self.database = database
                self.served = served
            }

            deinit {
                preparing?.cancel()
            }

            func token() async -> Swift.String {
                if let preparing { return await preparing.value }
                let preparing = Task { [database, served] in await Self.opened(database, served) }
                self.preparing = preparing
                return await preparing.value
            }

            private static func opened(_ database: PostgreSQL.Database, _ served: Delivery.Server.Served) async -> Swift.String {
                do throws(any Swift.Error) {
                    try await database.write { (connection: borrowing PostgreSQL.Connection) throws(ISO.`9075`.`3`.Error) in
                        _ = try connection.execute(#"UPDATE "messages" SET "cancelled" = NULL, "attempts" = 1000000"#)
                        _ = try connection.execute(#"UPDATE "attempts" SET "status" = 500"#)
                    }
                    let seller = Delivery.Accounts(sending: { (request: HTTP.Router.Request) async throws(Never) -> HTTP.Router.Response in
                        var request = request
                        request.headers.append(`Request Growth Tests`.authorization(`Request Growth Tests`.secret))
                        return await Delivery.Server.Served.answer(served, request)
                    })
                    return try await seller.renew(owner: .init(`Request Growth Tests`.owner)).token.text
                } catch {
                    Issue.record("the filled store could not be prepared: \(error)")
                    return ""
                }
            }

            func next() -> Swift.Int {
                taken += 1
                return taken
            }
        }

        static let owner = "growth"

        static let secret = "shared"

        @Test func `every request is measured at two sizes of the store`() async throws {
            let path = try #require(Environment.read("DELIVERY_GROWTH"))
            let database = try #require(PostgreSQL.Test.Database.current)
            try await Delivery.Store.install(Delivery.Store(database))
            let served = try await Self.served(over: database)

            let growth = PostgreSQL.Fill.Growth(
                target: "Delivery Server",
                columns: [.init(name: "owner", value: Self.owner)],
                pins: [
                    .init(table: "messages", column: "destination", value: "https://example.com/hook"),
                    .init(table: "messages", column: "method", value: "POST"),
                    .init(table: "messages", column: "headers", value: "content-type: text/plain"),
                    .init(table: "accounts", column: "allowance", value: "1000000000"),
                ]
            )
            let lines = try await growth.lines(on: database) {
                Self.requests(served, Prepared(database: database, served: served))
            }
            try File(File.Path(path)).write.atomic(lines)
        }
    }

    extension `Request Growth Tests` {
        struct Stub: DNS.Resolver.`Protocol` {
            struct Unknown: Swift.Error {}

            func resolve(_ query: DNS.Query) async throws(Unknown) -> [IP.Address] { throw Unknown() }
        }

        static func served(over database: PostgreSQL.Database) async throws -> Delivery.Server.Served {
            try await Delivery.Server.Served(
                database: database,
                secret: .init(Self.secret),
                client: HTTP.Client.Public(
                    connect: { _ in .answered { _ in IETF.RFC.`9110`.Message.Response(status: .ok) } },
                    resolver: Stub(),
                    redirects: 0,
                    size: 0,
                    media: []
                ),
                now: { Time.Instant(secondsSinceUnixEpoch: 3_600) },
                make: {
                    var generator = Swift.SystemRandomNumberGenerator()
                    return Secret.Token(Secret(using: &generator))
                },
                name: { .random() }
            )
        }

        static func authorization(_ token: Swift.String) -> HTTP.Field {
            HTTP.Field(name: .init(unchecked: "Authorization"), value: .init(unchecked: "Bearer \(token)"))
        }

        static func ask(
            _ served: Delivery.Server.Served,
            _ method: HTTP.Method,
            _ target: Swift.String,
            bearer: Swift.String? = nil,
            body: Swift.String? = nil
        ) async -> PostgreSQL.Fill.Growth.Answer {
            var request: HTTP.Router.Request
            do throws(any Swift.Error) {
                request = HTTP.Router.Request(method: method, target: try HTTP.Target(target), content: body.map { Swift.Array($0.utf8).map { Byte(bitPattern: $0) } })
            } catch {
                return .init(bytes: 0, refusal: "\(target) is no target: \(error)")
            }
            if let bearer { request.headers.append(Self.authorization(bearer)) }
            let answer = await Delivery.Server.Served.answer(served, request)
            let code = answer.status.code
            return .init(bytes: Cardinal(Swift.UInt(answer.content?.count ?? 0)), refusal: code == 200 ? nil : "it answers with status \(code)")
        }

        static func requests(_ served: Delivery.Server.Served, _ prepared: Prepared) -> [PostgreSQL.Fill.Growth.Request] {
            let owner = Self.owner
            let secret = Self.secret
            return [
                .init(name: "GET /health") {
                    _ = await prepared.token()
                    return await Self.ask(served, .get, "/health")
                },
                .init(name: "GET /health/live") {
                    await Self.ask(served, .get, "/health/live")
                },
                .init(name: "POST /v2/publish/{destination}") {
                    await Self.ask(served, .post, "/v2/publish/https://example.com/hook", bearer: await prepared.token(), body: "hello")
                },
                .init(name: "GET /v2/messages/{id}") {
                    await Self.ask(served, .get, "/v2/messages/1", bearer: await prepared.token())
                },
                .init(name: "DELETE /v2/messages/{id}") {
                    let id = Swift.String(await prepared.next(), radix: 16)
                    return await Self.ask(served, .delete, "/v2/messages/\(id)", bearer: await prepared.token())
                },
                .init(name: "GET /v2/keys") {
                    await Self.ask(served, .get, "/v2/keys", bearer: await prepared.token())
                },
                .init(name: "POST /accounts/{owner}") {
                    await Self.ask(served, .post, "/accounts/opened_\(await prepared.next())", bearer: secret)
                },
                .init(name: "PUT /accounts/{owner}/allowance") {
                    await Self.ask(served, .put, "/accounts/2/allowance?allowance=5", bearer: secret)
                },
                .init(name: "PUT /accounts/{owner}/token") {
                    await Self.ask(served, .put, "/accounts/3/token", bearer: secret)
                },
                .init(name: "GET /accounts/{owner}/usage") {
                    await Self.ask(served, .get, "/accounts/\(owner)/usage?from=0&to=86400", bearer: secret)
                },
            ]
        }
    }
#endif
