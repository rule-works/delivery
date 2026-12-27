import Byte
import Clock_Concurrency
public import Delivery
public import Delivery_Server
import Environment
import HTTP
import HTTP_Client
import HTTP_Client_Public
import HTTP_Server
import HTTP_Server_Command
import HTTP_Server_Socket
import IETF_RFC_9110
import ISO_9945_Kernel_Time
import SQLite
import SQLite_SQL
import Secret
import Time

extension Delivery.Server.Check {
    public static func serve() async throws(Delivery.Server.Check.Failure) {
        guard let secret = Environment.Name(rawValue: Delivery.Server.Command.secret).flatMap({ Environment.read.nonempty($0) }) else {
            throw Failure.missing(Delivery.Server.Command.secret)
        }
        guard let port = Environment.Name(rawValue: "PORT").flatMap({ Environment.read.nonempty($0) }).flatMap({ Swift.UInt16($0) }) else {
            throw Failure.missing("PORT")
        }
        let served: Delivery.Server.Served
        do {
            served = try await Delivery.Server.Served(
                database: try SQLite.Database(),
                secret: .init(secret),
                client: HTTP.Client.Public(
                    connect: { _ in .answered { request in written(request) } },
                    resolver: Resolver(),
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
        } catch {
            throw .unserved("\(error)")
        }
        let address = HTTP.Server.Address(port: .init(port))
        do {
            try await served.responder.serve(host: address.bind, port: address.port, beside: [{ await served.work(on: Swift.ContinuousClock()) }])
        } catch {
            throw .unserved("\(error)")
        }
    }

    static func written(_ request: IETF.RFC.`9110`.Message.Request<[Byte]>) -> IETF.RFC.`9110`.Message.Response<[Byte]> {
        let field = { (name: HTTP.Field.Name) in request.headers.first { $0.name == name }?.value.text ?? "-" }
        let body = (request.content ?? []).map { Swift.String(Swift.UInt16(Swift.UInt8(bitPattern: $0)) | 0x100, radix: 16).dropFirst() }.joined()
        print("delivery \(field(.init(unchecked: "Upstash-Message-Id"))) \(field(.init(unchecked: "Upstash-Signature"))) \(body)")
        return IETF.RFC.`9110`.Message.Response(status: .ok)
    }
}
