import Byte
import Delivery
import Delivery_QStash
import Delivery_Store
import HTTP
import HTTP_Router
import HTTP_Router_Interface
import IETF_RFC_3986
import IETF_RFC_9110
import SQLite
import SQLite_SQL
import Standard_Library_Extensions_Test_Support
import Testing
import Time
import Upstash
import Upstash_QStash

@Suite(.hang) struct `Upstash.QStash.API Tests` {
    static func bytes(_ text: Swift.String) -> [Byte] { Swift.Array(text.utf8).map { Byte(bitPattern: $0) } }

    static func field(_ name: Swift.String, _ value: Swift.String) -> HTTP.Field {
        HTTP.Field(name: .init(unchecked: name), value: .init(unchecked: value))
    }

    static func publish(_ target: Swift.String, _ fields: [(Swift.String, Swift.String)] = [], body: Swift.String = "{}") throws -> HTTP.Router.Request {
        var request = HTTP.Router.Request(method: .post, target: try HTTP.Target(target), content: bytes(body))
        request.headers.append(field("Authorization", "Bearer token"))
        request.headers.append(field("Upstash-Method", "POST"))
        request.headers.append(field("Upstash-Telemetry-Sdk", "upstash-qstash-js@2"))
        for (name, value) in fields {
            request.headers.append(field(name, value))
        }
        return request
    }

    static func service(owner: Swift.String = "a", on database: SQLite.Database) -> (Delivery.Messages, @Sendable (HTTP.Router.Request) async -> HTTP.Router.Response) {
        let now: @Sendable () -> Time.Instant = { .init(secondsSinceUnixEpoch: 1000) }
        let messages = Delivery.Messages(database, owner: .init(owner), now: now, name: { .init("msg_1") })
        return (messages, Upstash.QStash.API.served(Upstash.QStash.API(over: messages, keys: keys, now: now)))
    }

    static let keys = Upstash.QStash.Signature.Keys(current: "sig_current_key_of_32_characters", next: "sig_next")

    static func database() async throws -> SQLite.Database {
        let database = try SQLite.Database()
        try await Delivery.Store.install(Delivery.Store(database))
        return database
    }

    @Test func `a publish as the SDK prints it becomes one message, with QStash's defaults`() async throws {
        let (messages, serve) = Self.service(on: try await Self.database())
        let response = await serve(
            try Self.publish(
                "/v2/publish/https://example.com/hook?a=b",
                [("Content-Type", "application/json"), ("Upstash-Forward-X-Customer", "c1"), ("Upstash-Delay", "1m")],
                body: #"{"hello":"world"}"#
            )
        )
        #expect(response.status == .ok)
        #expect(response.content == Self.bytes(#"{"messageId":"msg_1"}"#))
        let message = try await messages.message(id: .init("msg_1")).message
        #expect(message.destination.uri.value == "https://example.com/hook?a=b")
        #expect(message.method == .post)
        #expect(message.limit == 4)
        #expect(message.due == Time.Instant(secondsSinceUnixEpoch: 1060))
        #expect(message.headers == [Self.field("Content-Type", "application/json"), Self.field("X-Customer", "c1")])
        #expect(message.body == Self.bytes(#"{"hello":"world"}"#))
    }

    @Test func `not-before wins over a delay, and retries are attempts less one`() async throws {
        let (messages, serve) = Self.service(on: try await Self.database())
        let response = await serve(
            try Self.publish("/v2/publish/https://example.com/hook", [("Upstash-Delay", "1m"), ("Upstash-Not-Before", "5000"), ("Upstash-Retries", "0")])
        )
        #expect(response.status == .ok)
        let message = try await messages.message(id: .init("msg_1")).message
        #expect(message.due == Time.Instant(secondsSinceUnixEpoch: 5000))
        #expect(message.limit == 1)
    }

    @Test func `the largest number of retries gives one attempt more, and the largest number there is is refused`() async throws {
        let (messages, serve) = Self.service(on: try await Self.database())
        let refused = await serve(try Self.publish("/v2/publish/https://example.com/hook", [("Upstash-Retries", "\(Swift.UInt.max)")]))
        #expect(refused.status == .badRequest)
        await #expect(throws: Delivery.Refusal.notFound) { try await messages.message(id: .init("msg_1")) }
        let response = await serve(try Self.publish("/v2/publish/https://example.com/hook", [("Upstash-Retries", "100")]))
        #expect(response.status == .ok)
        #expect(try await messages.message(id: .init("msg_1")).message.limit == 101)
    }

    @Test func `a feature that is not served is refused by name, and nothing is kept`() async throws {
        let (messages, serve) = Self.service(on: try await Self.database())
        for (name, value) in [("Upstash-Callback", "https://example.com/done"), ("Upstash-Deduplication-Id", "d1"), ("Upstash-Failure-Callback-Retries", "1")] {
            let response = await serve(try Self.publish("/v2/publish/https://example.com/hook", [(name, value)]))
            #expect(response.status == .badRequest)
            #expect(response.content == Self.bytes(#"{"error":"\#(name) is not served"}"#))
        }
        await #expect(throws: Delivery.Refusal.notFound) { try await messages.message(id: .init("msg_1")) }
    }

    @Test func `a method that is not served is refused, and one that is served is the message's`() async throws {
        let (messages, serve) = Self.service(on: try await Self.database())
        for method in ["CONNECT", "FOO"] {
            var request = try Self.publish("/v2/publish/https://example.com/hook")
            request.headers.remove(.init(unchecked: "Upstash-Method"))
            request.headers.append(Self.field("Upstash-Method", method))
            #expect(await serve(request).content == Self.bytes(#"{"error":"the method \#(method) is not served"}"#))
        }
        await #expect(throws: Delivery.Refusal.notFound) { try await messages.message(id: .init("msg_1")) }
        var request = try Self.publish("/v2/publish/https://example.com/hook")
        request.headers.remove(.init(unchecked: "Upstash-Method"))
        request.headers.append(Self.field("Upstash-Method", "PATCH"))
        #expect(await serve(request).status == .ok)
        #expect(try await messages.message(id: .init("msg_1")).message.method == .patch)
    }

    @Test func `a forwarded header that is no field is refused, and nothing is kept`() async throws {
        let (messages, serve) = Self.service(on: try await Self.database())
        #expect(await serve(try Self.publish("/v2/publish/https://example.com/hook", [("Upstash-Forward-Bad Name", "x")])).status == .badRequest)
        await #expect(throws: Delivery.Refusal.notFound) { try await messages.message(id: .init("msg_1")) }
    }

    @Test func `a number over its bound is refused, and a field that is no number of its kind is not read as a publish`() async throws {
        let (messages, serve) = Self.service(on: try await Self.database())
        for (name, value) in [("Upstash-Retries", "9223372036854775807"), ("Upstash-Delay", "9223372036854775807s"), ("Upstash-Delay", "400d"), ("Upstash-Not-Before", "9223372036854775807")] {
            #expect(await serve(try Self.publish("/v2/publish/https://example.com/hook", [(name, value)])).status == .badRequest)
        }
        #expect(await serve(try Self.publish("/v2/publish/https://example.com/hook", [("Upstash-Delay", "10")])).status == .badRequest)
        await #expect(throws: Delivery.Refusal.notFound) { try await messages.message(id: .init("msg_1")) }
    }

    @Test func `a destination that is no public address is refused`() async throws {
        let (_, serve) = Self.service(on: try await Self.database())
        for target in ["/v2/publish/my-url-group", "/v2/publish/http://127.0.0.1/hook", "/v2/publish/http://localhost/hook"] {
            #expect(await serve(try Self.publish(target)).status == .badRequest)
        }
    }

    @Test func `a waiting message is read as QStash gives it, and a cancelled one is not found`() async throws {
        let (_, serve) = Self.service(on: try await Self.database())
        _ = await serve(try Self.publish("/v2/publish/https://example.com/hook", [("Upstash-Forward-X-Customer", "c1"), ("Upstash-Forward-X-Customer", "c2"), ("Upstash-Retries", "2")]))
        let client = Upstash.QStash.API(sending: serve)
        let message = try await client.messages.get(id: "msg_1")
        #expect(
            message
                == Upstash.QStash.Message(
                    id: "msg_1",
                    destination: "https://example.com/hook",
                    method: "POST",
                    header: ["X-Customer": ["c1", "c2"]],
                    body: Self.bytes("{}"),
                    maxRetries: 2,
                    notBefore: Time.Instant(secondsSinceUnixEpoch: 1000),
                    createdAt: Time.Instant(secondsSinceUnixEpoch: 1000)
                )
        )
        #expect(try await client.messages.cancel(id: "msg_1") == Upstash.QStash.Cancelled(cancelled: 1))
        await #expect(throws: Upstash.QStash.Failure.refused(Upstash.QStash.Error(error: "message not found"), .notFound)) {
            try await client.messages.get(id: "msg_1")
        }
        await #expect(throws: Upstash.QStash.Failure.refused(Upstash.QStash.Error(error: "message not found"), .notFound)) {
            try await client.messages.cancel(id: "msg_9")
        }
    }

    @Test func `one owner does not read another owner's message`() async throws {
        let database = try await Self.database()
        let (_, serve) = Self.service(owner: "a", on: database)
        _ = await serve(try Self.publish("/v2/publish/https://example.com/hook"))
        let (_, other) = Self.service(owner: "b", on: database)
        await #expect(throws: Upstash.QStash.Failure.refused(Upstash.QStash.Error(error: "message not found"), .notFound)) {
            try await Upstash.QStash.API(sending: other).messages.get(id: "msg_1")
        }
    }

    @Test func `the keys endpoint gives the caller's signing keys`() async throws {
        let (_, serve) = Self.service(on: try await Self.database())
        let client = Upstash.QStash.API(sending: serve)
        #expect(try await client.keys.get() == Self.keys)
    }

    @Test func `an attempt is signed over the destination as it was published, the body as sent, and names its owner`() async throws {
        let database = try await Self.database()
        let (_, serve) = Self.service(on: database)
        let address = "https://Example.com:443/a%2Fb/?x=1&y"
        let response = await serve(try Self.publish("/v2/publish/" + address, [("Upstash-Forward-Upstash-Signature", "forged")], body: "hello"))
        #expect(response.status == .ok)
        let moment = Time.Instant(secondsSinceUnixEpoch: 1000)
        let leased = try await Delivery.Queue(database, now: { moment }).lease(limit: 1, excluding: [])
        #expect(leased.map(\.owner) == [Delivery.Owner("a")])
        let headers = try #require(leased.first.flatMap { Upstash.QStash.Signature.headers(for: $0, key: Self.keys.current, moment: moment) })
        let claims = try Upstash.QStash.Signature.claims(destination: address, body: Self.bytes("hello"), moment: 1000, id: "msg_1.1")
        #expect(
            headers == [
                Self.field("Upstash-Signature", try #require(Upstash.QStash.Signature(claims, key: Self.keys.current)).token),
                Self.field("Upstash-Message-Id", "msg_1"),
                Self.field("Upstash-Retried", "0"),
            ]
        )
    }
}
