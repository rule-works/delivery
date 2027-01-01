import Byte
import Delivery
import Delivery_Dispatch
import Delivery_HTTP_Client
import Delivery_QStash
import Delivery_Store
import Domain_Name_System
import HTTP
import HTTP_Client
import HTTP_Client_Public
import HTTP_Router
import HTTP_Router_Interface
import IETF_RFC_1035
import IETF_RFC_3986
import IETF_RFC_9110
import IETF_RFC_9110_Additional_Status_Codes
import IP_Address
import SQLite
import SQLite_SQL
import Secret
import Standard_Library_Extensions_Test_Support
import Synchronization
import Testing
import Time
import Upstash
import Upstash_QStash

@Suite(.hang) struct `Upstash.QStash.Account Tests` {
    struct Stub: DNS.Resolver.`Protocol` {
        struct Unknown: Swift.Error {}

        func resolve(_ query: DNS.Query) async throws(Unknown) -> [IP.Address] {
            guard query.name.name.lowercased() == "example.com" else { throw Unknown() }
            return [.v4(IETF.RFC.`791`.IPv4.Address(Byte(bitPattern: 93), Byte(bitPattern: 184), Byte(bitPattern: 215), Byte(bitPattern: 14)))]
        }
    }

    final class Sent: Swift.Sendable {
        // SAFETY: a Mutex, not an actor: it guards only short appends and reads of this record, none across an await; no atomic holds a collection.
        let requests = Mutex<[IETF.RFC.`9110`.Message.Request<[Byte]>]>([])
    }

    static func bytes(_ text: Swift.String) -> [Byte] { Swift.Array(text.utf8).map { Byte(bitPattern: $0) } }

    static let moment = Time.Instant(secondsSinceUnixEpoch: 86_400 * 20_000 + 50)

    static func publish(token: Swift.String?, body: Swift.String = "hello") throws -> HTTP.Router.Request {
        var request = HTTP.Router.Request(method: .post, target: try HTTP.Target("/v2/publish/https://example.com/hook?a=b"), content: bytes(body))
        if let token {
            request.headers.append(HTTP.Field(name: .init(unchecked: "Authorization"), value: .init(unchecked: "Bearer \(token)")))
        }
        request.headers.append(HTTP.Field(name: .init(unchecked: "Upstash-Retries"), value: .init(unchecked: "0")))
        return request
    }

    struct Service {
        let accounts: Delivery.Accounts
        let serve: @Sendable (HTTP.Router.Request) async -> HTTP.Router.Response
        let dispatch: Delivery.Dispatch
        let sent: Sent
    }

    static func service(status: IETF.RFC.`9110`.Status = .ok) async throws -> Service {
        let database = try SQLite.Database()
        try await Delivery.Store.install(Delivery.Store(database))
        let now: @Sendable () -> Time.Instant = { moment }
        let secrets = Atomic<Int>(0)
        let names = Atomic<Int>(0)
        let accounts = Delivery.Accounts(database, now: now) {
            .init("secret_of_at_least_32_characters_\(secrets.add(1, ordering: .sequentiallyConsistent).newValue)")
        }
        let admission = Delivery.Admission(database)
        let serve = Upstash.QStash.API.answer(
            over: admission,
            messages: { owner in
                Delivery.Messages(database, owner: owner, now: now) {
                    .init("msg_\(names.add(1, ordering: .sequentiallyConsistent).newValue)")
                }
            },
            now: now
        )
        let sent = Sent()
        let client = HTTP.Client.Public(
            connect: { _ in
                .answered { request in
                    sent.requests.withLock { $0.append(request) }
                    return IETF.RFC.`9110`.Message.Response(status: status)
                }
            },
            resolver: Stub(),
            redirects: 0,
            size: 0,
            media: []
        )
        let sender = Delivery.Sender(over: client, signing: Upstash.QStash.Signature.signing(over: admission, now: now))
        return Service(accounts: accounts, serve: serve, dispatch: Delivery.Dispatch(queue: Delivery.Queue(database, now: now), sender: sender), sent: sent)
    }

    @Test func `a request without a token, or with an unknown one, is unauthorized, and nothing is kept`() async throws {
        let service = try await Self.service()
        _ = try await service.accounts.open(owner: .init("acct_1"), allowance: nil)
        #expect(await service.serve(try Self.publish(token: nil)).status == .unauthorized)
        let response = await service.serve(try Self.publish(token: "secret_of_at_least_32_characters_9"))
        #expect(response.status == .unauthorized)
        #expect(response.content == Self.bytes(#"{"error":"unauthorized"}"#))
        #expect(try await service.dispatch.pass(limit: 10).isEmpty)
    }

    @Test func `a request whose account cannot be looked up is answered 503, not 401`() async throws {
        let answer = Upstash.QStash.API.answer(
            over: Delivery.Admission(holder: { _ throws(Delivery.Refusal) in throw .unavailable }, account: { _ throws(Delivery.Refusal) in throw .unavailable }),
            messages: { _ in `Upstash.QStash.Messages Tests`.unavailable },
            now: { Self.moment }
        )
        let response = await answer(try Self.publish(token: "secret_1"))
        #expect(response.status == .serviceUnavailable)
        #expect(response.content == Self.bytes(#"{"error":"the service is not available"}"#))
    }

    @Test func `a publish with an account's token is sent signed with that account's current key, and counts as one attempt`() async throws {
        let service = try await Self.service()
        let first = try await service.accounts.open(owner: .init("acct_1"), allowance: nil)
        let second = try await service.accounts.open(owner: .init("acct_2"), allowance: nil)
        #expect(first.token != second.token)
        #expect(await service.serve(try Self.publish(token: second.token.text)).status == .ok)
        #expect(try await service.dispatch.pass(limit: 10).count == 1)
        let request = try #require(service.sent.requests.withLock { $0.first })
        let claims = try Upstash.QStash.Signature.claims(destination: "https://example.com/hook?a=b", body: Self.bytes("hello"), moment: Self.moment.seconds, id: "msg_1.1")
        let token = try #require(Upstash.QStash.Signature(claims, key: .init(second.signing.current))).token
        #expect(request.headers[.init(unchecked: "Upstash-Signature")].map(\.description) == [token])
        let day = Time.Instant(secondsSinceUnixEpoch: 86_400 * 20_000)
        #expect(try await service.accounts.usage(owner: .init("acct_2"), from: day, to: day + .seconds(86_400)) == Delivery.Usage(attempts: 1))
        #expect(try await service.accounts.usage(owner: .init("acct_1"), from: day, to: day + .seconds(86_400)) == Delivery.Usage(attempts: 0))
        let keys = try await Upstash.QStash.API(sending: { request in
            var request = request
            request.headers.append(HTTP.Field(name: .init(unchecked: "Authorization"), value: .init(unchecked: "Bearer \(second.token.text)")))
            return await service.serve(request)
        }).keys.get()
        #expect(keys == Upstash.QStash.Signature.Keys(current: .init(second.signing.current), next: .init(second.signing.next)))
    }

    @Test func `the headers of a publish that carry a credential reach the destination only as an Upstash-Forward field, and never the token or a cookie`() async throws {
        let service = try await Self.service()
        let account = try await service.accounts.open(owner: .init("acct_1"), allowance: nil)
        var request = try Self.publish(token: account.token.text)
        request.headers.append(HTTP.Field(name: .init(unchecked: "Cookie"), value: .init(unchecked: "session=abc")))
        request.headers.append(HTTP.Field(name: .init(unchecked: "Proxy-Authorization"), value: .init(unchecked: "Basic eDp5")))
        request.headers.append(HTTP.Field(name: .init(unchecked: "Upstash-Forward-Authorization"), value: .init(unchecked: "Bearer theirs")))
        #expect(await service.serve(request).status == .ok)
        #expect(try await service.dispatch.pass(limit: 10).count == 1)
        let sent = try #require(service.sent.requests.withLock { $0.first })
        let field = { (name: Swift.String) in sent.headers[.init(unchecked: name)].map(\.description) }
        #expect(field("Authorization") == ["Bearer theirs"])
        #expect(field("Cookie").isEmpty)
        #expect(field("Proxy-Authorization").isEmpty)
        #expect(!sent.headers.map { $0.value.description }.contains { $0.contains(account.token.text) })
    }

    @Test func `an account that used its allowance for the day is refused with 429`() async throws {
        let service = try await Self.service()
        let credentials = try await service.accounts.open(owner: .init("acct_1"), allowance: 1)
        #expect(await service.serve(try Self.publish(token: credentials.token.text)).status == .ok)
        #expect(try await service.dispatch.pass(limit: 10).count == 1)
        let response = await service.serve(try Self.publish(token: credentials.token.text))
        #expect(response.status == .tooManyRequests)
        #expect(response.content == Self.bytes(#"{"error":"the daily message limit is reached"}"#))
    }

    @Test func `messages still waiting count against the allowance, so a burst before the first attempt is refused at it`() async throws {
        let service = try await Self.service(status: .internalServerError)
        let credentials = try await service.accounts.open(owner: .init("acct_1"), allowance: 2)
        #expect(await service.serve(try Self.publish(token: credentials.token.text)).status == .ok)
        #expect(await service.serve(try Self.publish(token: credentials.token.text)).status == .ok)
        #expect(await service.serve(try Self.publish(token: credentials.token.text)).status == .tooManyRequests)
        #expect(try await service.dispatch.pass(limit: 10).count == 2)
        #expect(await service.serve(try Self.publish(token: credentials.token.text)).status == .tooManyRequests)
    }

    @Test func `a renewed token replaces the old one, and the signing keys stay`() async throws {
        let service = try await Self.service()
        let opened = try await service.accounts.open(owner: .init("acct_1"), allowance: nil)
        let renewed = try await service.accounts.renew(owner: .init("acct_1"))
        #expect(renewed.token != opened.token)
        #expect(renewed.signing == opened.signing)
        #expect(await service.serve(try Self.publish(token: opened.token.text)).status == .unauthorized)
        #expect(await service.serve(try Self.publish(token: renewed.token.text)).status == .ok)
        await #expect(throws: Delivery.Refusal.unreadable("the account exists")) { try await service.accounts.open(owner: .init("acct_1"), allowance: nil) }
        await #expect(throws: Delivery.Refusal.notFound) { try await service.accounts.renew(owner: .init("acct_9")) }
    }
}
