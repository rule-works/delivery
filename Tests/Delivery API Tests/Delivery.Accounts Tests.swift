import Byte
import Cardinal
import Delivery
import Delivery_API
import Delivery_Store
import HTTP
import HTTP_Router
import HTTP_Router_Interface
import HTTP_Router_JSON
import IETF_RFC_9110
import SQLite
import SQLite_SQL
import Secret
import Standard_Library_Extensions_Test_Support
import Synchronization
import Testing
import Time

@Suite(.hang) struct `Delivery.Accounts Tests` {
    static let moment = Time.Instant(secondsSinceUnixEpoch: 86_400 * 20_000 + 50)

    static let day = Time.Instant(secondsSinceUnixEpoch: 86_400 * 20_000)

    static let secret = "shared"

    struct Side {
        let accounts: Delivery.Accounts
        let messages: Delivery.Messages
        let queue: Delivery.Queue
    }

    static func side() async throws -> Side {
        let database = try SQLite.Database()
        try await Delivery.Store.install(Delivery.Store(database))
        let now: @Sendable () -> Time.Instant = { moment }
        let made = Atomic<Int>(0)
        let accounts = Delivery.Accounts(
            database,
            now: now,
            secret: {
                .init("made_\(made.add(1, ordering: .sequentiallyConsistent).newValue)")
            }
        )
        return Side(
            accounts: accounts,
            messages: Delivery.Messages(database, owner: .init("acct_1"), now: now, name: { .init("msg_1") }),
            queue: Delivery.Queue(database, now: now)
        )
    }

    static func client(of accounts: Delivery.Accounts, bearer: Swift.String? = secret, secret: Swift.String = secret) -> Delivery.Accounts {
        let answer = Delivery.Accounts.answer(over: accounts, secret: .init(secret))
        return Delivery.Accounts(sending: { (request: HTTP.Router.Request) async throws(Never) -> HTTP.Router.Response in
            var request = request
            if let bearer {
                request.headers.append(HTTP.Field(name: .init(unchecked: "Authorization"), value: .init(unchecked: "Bearer \(bearer)")))
            }
            return await answer(request)
        })
    }

    static func result<Value>(_ ask: () async throws(Delivery.Refusal) -> Value) async -> Swift.Result<Value, Delivery.Refusal> {
        do throws(Delivery.Refusal) {
            return .success(try await ask())
        } catch {
            return .failure(error)
        }
    }

    static func succeeded<Value>(_ result: Swift.Result<Value, Delivery.Refusal>) -> Swift.Bool {
        switch result {
        case .success: true
        case .failure: false
        }
    }

    @Test func `every call sent through the transport equals the store's answer called directly`() async throws {
        let direct = try await Self.side()
        let served = try await Self.side()
        let sent = Self.client(of: served.accounts)
        let (first, second, nobody) = (Delivery.Owner("acct_1"), Delivery.Owner("acct 2/ü"), Delivery.Owner("acct_9"))

        let opened = await Self.result { () async throws(Delivery.Refusal) in try await direct.accounts.open(owner: first, allowance: 5) }
        #expect(await Self.result { () async throws(Delivery.Refusal) in try await sent.open(owner: first, allowance: 5) } == opened)
        #expect(Self.succeeded(opened))
        let again = await Self.result { () async throws(Delivery.Refusal) in try await direct.accounts.open(owner: first, allowance: nil) }
        #expect(await Self.result { () async throws(Delivery.Refusal) in try await sent.open(owner: first, allowance: nil) } == again)
        #expect(again == .failure(.unreadable("the account exists")))
        let other = await Self.result { () async throws(Delivery.Refusal) in try await direct.accounts.open(owner: second, allowance: nil) }
        #expect(await Self.result { () async throws(Delivery.Refusal) in try await sent.open(owner: second, allowance: nil) } == other)
        #expect(Self.succeeded(other))

        let limited = await Self.result { () async throws(Delivery.Refusal) in try await direct.accounts.limit(owner: first, allowance: 5) }
        #expect(await Self.result { () async throws(Delivery.Refusal) in try await sent.limit(owner: first, allowance: 5) } == limited)
        #expect(limited == .success(.init(allowance: 5)))
        let unlimited = await Self.result { () async throws(Delivery.Refusal) in try await direct.accounts.limit(owner: first, allowance: nil) }
        #expect(await Self.result { () async throws(Delivery.Refusal) in try await sent.limit(owner: first, allowance: nil) } == unlimited)
        #expect(unlimited == .success(.init(allowance: nil)))

        let renewed = await Self.result { () async throws(Delivery.Refusal) in try await direct.accounts.renew(owner: first) }
        #expect(await Self.result { () async throws(Delivery.Refusal) in try await sent.renew(owner: first) } == renewed)
        #expect(Self.succeeded(renewed))
        let missing = await Self.result { () async throws(Delivery.Refusal) in try await direct.accounts.renew(owner: nobody) }
        #expect(await Self.result { () async throws(Delivery.Refusal) in try await sent.renew(owner: nobody) } == missing)
        #expect(missing == .failure(.notFound))

        for side in [direct, served] {
            let message = try await side.messages.publish(draft: .init(destination: try Delivery.Destination("https://example.com/hook"), limit: 1))
            _ = try await side.queue.lease(limit: 1, excluding: [])
            _ = try await side.queue.record(message: message.id, number: 1, outcome: .answered(status: 200))
        }
        let end = Self.day + .seconds(86_400)
        for owner in [first, second, nobody] {
            let used = await Self.result { () async throws(Delivery.Refusal) in try await direct.accounts.usage(owner: owner, from: Self.day, to: end) }
            #expect(await Self.result { () async throws(Delivery.Refusal) in try await sent.usage(owner: owner, from: Self.day, to: end) } == used)
        }
        #expect(try await sent.usage(owner: first, from: Self.day, to: end) == Delivery.Usage(attempts: 1))
        #expect(try await sent.usage(owner: first, from: end, to: end + .seconds(86_400)) == Delivery.Usage(attempts: 0))
        for owner in [first, nobody] {
            let closed = await Self.result { () async throws(Delivery.Refusal) in try await direct.accounts.close(owner: owner) }
            #expect(await Self.result { () async throws(Delivery.Refusal) in try await sent.close(owner: owner) } == closed)
        }
        #expect(try await sent.usage(owner: first, from: Self.day, to: end) == Delivery.Usage(attempts: 1))
    }

    @Test func `a call without the shared secret is refused with 401, and nothing is opened`() async throws {
        let side = try await Self.side()
        let answer = Delivery.Accounts.answer(over: side.accounts, secret: .init(Self.secret))
        var request = HTTP.Router.Request(method: .post, target: try HTTP.Target("/accounts/acct_1"))
        let bare = await answer(request)
        #expect(bare.status == .unauthorized)
        #expect(bare.headers[.contentType].map(\.description) == ["application/json"])
        #expect(bare.content == Swift.Array(#"{"error":"unauthorized"}"#.utf8).map { Byte(bitPattern: $0) })
        request.headers.append(HTTP.Field(name: .init(unchecked: "Authorization"), value: .init(unchecked: "Bearer sharee")))
        #expect(await answer(request).status == .unauthorized)
        for (bearer, secret) in [(nil, Self.secret), ("other", Self.secret), ("", ""), (nil, "")] as [(Swift.String?, Swift.String)] {
            let refused = await Self.result { () async throws(Delivery.Refusal) in
                try await Self.client(of: side.accounts, bearer: bearer, secret: secret).open(owner: .init("acct_1"), allowance: nil)
            }
            #expect(refused == .failure(.unavailable))
        }
        #expect(await Self.result { () async throws(Delivery.Refusal) in try await side.accounts.renew(owner: .init("acct_1")) } == .failure(.notFound))
        #expect(Self.succeeded(await Self.result { () async throws(Delivery.Refusal) in try await Self.client(of: side.accounts).open(owner: .init("acct_1"), allowance: nil) }))
    }

    @Test func `every refusal is written and read back as itself`() throws {
        for refusal in [Delivery.Refusal.notFound, .unreadable("the account exists"), .settled, .unavailable, .exhausted] {
            var response = HTTP.Router.Response(status: .ok)
            try Delivery.Refusal.refusal.serialize(refusal, into: &response)
            #expect(try Delivery.Refusal.refusal.parse(&response) == refusal)
        }
    }
}
