public import JSON
public import JSON_Macros
public import Secret

extension Delivery.Account {
    @Coded
    public struct Credentials: JSON.Coded, Swift.Hashable, Swift.Sendable {
        public let token: Secret.Token
        public let signing: Delivery.Account.Signing

        public init(token: Secret.Token, signing: Delivery.Account.Signing) {
            self.token = token
            self.signing = signing
        }
    }
}
