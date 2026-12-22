import Byte
public import Delivery
public import HTTP
public import HTTP_Client
public import HTTP_Client_Public
import IETF_RFC_3986
public import IETF_RFC_9110

extension Delivery.Sender {
    public init(
        over client: HTTP.Client.Public,
        signing: @escaping @Sendable (Delivery.Message.Leased) async -> IETF.RFC.`9110`.Message.Headers? = { _ in [] }
    ) {
        self.init(
            send: { input in
                let message = input.leased.message
                guard let signed = await signing(input.leased) else { return .unreachable }
                let request = IETF.RFC.`9110`.Message.Request<[Byte]>(
                    method: message.method,
                    target: .resource(message.destination.uri.settingFragment(nil)),
                    headers: message.headers.merging(signed, onlyOnce: Swift.Set(signed.map(\.name)), keeping: .later),
                    content: message.body
                )
                do throws(HTTP.Client.Public.Error) {
                    return .answered(status: try await client.send(request).status)
                } catch {
                    return .unreachable
                }
            }
        )
    }
}
