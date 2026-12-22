import HTTP
import HTTP_Client
import HTTP_Client_Public
public import IETF_RFC_3986

extension Delivery {
    public struct Destination: Swift.Hashable, Swift.Sendable {
        public let uri: IETF.RFC.`3986`.URI

        public init(_ text: some Swift.StringProtocol) throws(Delivery.Destination.Refusal) {
            let uri: IETF.RFC.`3986`.URI
            do throws(IETF.RFC.`3986`.Error) {
                uri = try IETF.RFC.`3986`.URI(text)
            } catch {
                throw .unreadable
            }
            do throws(HTTP.Client.Public.Error) {
                try HTTP.Client.Public.admit(uri)
            } catch {
                switch error {
                case .scheme: throw .scheme
                case .malformed: throw .host
                default: throw .unreachable
                }
            }
            self.uri = uri
        }

        package init(kept uri: IETF.RFC.`3986`.URI) {
            self.uri = uri
        }
    }
}
