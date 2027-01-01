import Byte
import Delivery
import Delivery_HTTP_Client
import Domain_Name_System
import HTTP
import HTTP_Client
import HTTP_Client_Public
import IETF_RFC_1035
import IETF_RFC_3986
import IETF_RFC_9110
import IP_Address
import Standard_Library_Extensions_Test_Support
import Testing
import Time

@Suite(.hang) struct `Delivery.Sender Tests` {
    struct Stub: DNS.Resolver.`Protocol` {
        struct Unknown: Swift.Error {}

        let table: [Swift.String: [IP.Address]]

        func resolve(_ query: DNS.Query) async throws(Unknown) -> [IP.Address] {
            guard let addresses = table[query.name.name.lowercased()] else { throw Unknown() }
            return addresses
        }
    }

    static func v4(_ a: Swift.UInt8, _ b: Swift.UInt8, _ c: Swift.UInt8, _ d: Swift.UInt8) -> IP.Address {
        .v4(IETF.RFC.`791`.IPv4.Address(Byte(bitPattern: a), Byte(bitPattern: b), Byte(bitPattern: c), Byte(bitPattern: d)))
    }

    static let resolver = Stub(table: ["example.com": [v4(93, 184, 215, 14)], "inside.example.com": [v4(10, 0, 0, 7)]])

    static func bytes(_ text: Swift.String) -> [Byte] { Swift.Array(text.utf8).map { Byte(bitPattern: $0) } }

    static func field(_ name: Swift.String, _ value: Swift.String) -> IETF.RFC.`9110`.Field {
        IETF.RFC.`9110`.Field(name: .init(unchecked: name), value: .init(unchecked: value))
    }

    static func leased(_ address: Swift.String, headers: IETF.RFC.`9110`.Message.Headers = [], method: IETF.RFC.`9110`.Method = .post) throws -> Delivery.Message.Leased {
        let moment = Time.Instant(secondsSinceUnixEpoch: 100)
        let message = Delivery.Message(
            id: .init("m1"),
            destination: try Delivery.Destination(address),
            method: method,
            headers: headers,
            body: bytes("{}"),
            due: moment,
            limit: 3,
            accepted: moment,
            cancelled: nil
        )
        return Delivery.Message.Leased(message: message, owner: Delivery.Owner("o1"), number: 2)
    }

    static func sender(
        answering answer: @escaping @Sendable (IETF.RFC.`9110`.Message.Request<[Byte]>) async -> IETF.RFC.`9110`.Message.Response<[Byte]>,
        signing: @escaping @Sendable (Delivery.Message.Leased) async -> IETF.RFC.`9110`.Message.Headers? = { _ in [] }
    ) -> Delivery.Sender {
        Delivery.Sender(
            over: HTTP.Client.Public(connect: { _ in .answered(by: answer) }, resolver: resolver, redirects: 0, size: 0, media: []),
            signing: signing
        )
    }

    @Test func `a sender made without a signing sends the message unsigned`() async throws {
        let sender = Delivery.Sender(
            over: HTTP.Client.Public(
                connect: { _ in .answered(by: { _ in IETF.RFC.`9110`.Message.Response(status: .ok) }) },
                resolver: Self.resolver,
                redirects: 0,
                size: 0,
                media: []
            )
        )
        #expect(await sender.send(leased: try Self.leased("https://example.com/hook")) == .answered(status: 200))
    }

    @Test func `a message is sent as it was accepted, with the headers of the signing, and the status is the outcome`() async throws {
        let leased = try Self.leased("https://example.com/hook?a=b", headers: [Self.field("Content-Type", "application/json")], method: .put)
        let sender = Self.sender(
            answering: { request in
                let asked =
                    request.method == IETF.RFC.`9110`.Method(rawValue: "PUT")
                    && request.target == .resource(IETF.RFC.`3986`.URI(unchecked: "https://example.com/hook?a=b"))
                    && request.headers[.init(unchecked: "Content-Type")].first?.description == "application/json"
                    && request.headers[.init(unchecked: "X-Signature")].first?.description == "attempt 2"
                    && request.content == Self.bytes("{}")
                return IETF.RFC.`9110`.Message.Response(status: asked ? .noContent : .badRequest)
            },
            signing: { leased in [Self.field("X-Signature", "attempt \(leased.number)")] }
        )
        #expect(await sender.send(leased: leased) == .answered(status: 204))
    }

    @Test func `a refusal of the destination is the outcome, with its status`() async throws {
        let sender = Self.sender(answering: { _ in IETF.RFC.`9110`.Message.Response(status: .serviceUnavailable) })
        #expect(await sender.send(leased: try Self.leased("https://example.com/hook")) == .answered(status: 503))
    }

    @Test func `a redirect is not followed: its status is the outcome`() async throws {
        let sender = Self.sender(answering: { request in
            guard request.target.path?.description == "/hook" else { return IETF.RFC.`9110`.Message.Response(status: .ok) }
            return IETF.RFC.`9110`.Message.Response(
                status: .found,
                headers: [IETF.RFC.`9110`.Field(name: .location, value: .init(unchecked: "/elsewhere"))]
            )
        })
        #expect(await sender.send(leased: try Self.leased("https://example.com/hook")) == .answered(status: 302))
    }

    @Test func `a name that resolves to a private address is not sent to`() async throws {
        let sender = Self.sender(answering: { _ in IETF.RFC.`9110`.Message.Response(status: .ok) })
        #expect(await sender.send(leased: try Self.leased("https://inside.example.com/hook")) == .unreachable)
    }

    @Test func `a name that does not resolve is unreachable`() async throws {
        let sender = Self.sender(answering: { _ in IETF.RFC.`9110`.Message.Response(status: .ok) })
        #expect(await sender.send(leased: try Self.leased("https://nowhere.example.org/hook")) == .unreachable)
    }

    @Test func `a message whose signing gives nothing is not sent`() async throws {
        let sender = Self.sender(answering: { _ in IETF.RFC.`9110`.Message.Response(status: .ok) }, signing: { _ in nil })
        #expect(await sender.send(leased: try Self.leased("https://example.com/hook")) == .unreachable)
    }

    @Test func `a header of the signing replaces the message's header of that name, whatever its case`() async throws {
        let sender = Self.sender(
            answering: { request in
                let sent = request.headers[.init(unchecked: "X-Signature")].map(\.description)
                return IETF.RFC.`9110`.Message.Response(status: sent == ["ours"] ? .ok : .badRequest)
            },
            signing: { _ in [Self.field("X-Signature", "ours")] }
        )
        let leased = try Self.leased("https://example.com/hook", headers: [Self.field("x-signature", "theirs")])
        #expect(await sender.send(leased: leased) == .answered(status: 200))
    }
}
