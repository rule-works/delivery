public import Cardinal
public import Interface
public import Time

extension Delivery {
    @Interface(inputConformances: ["Swift.Equatable", "Swift.Sendable"])
    public struct Accounts: Accounts.Interface, Sendable {
        public protocol Interface {
            func open(owner: Delivery.Owner, allowance: Cardinal?) async throws(Delivery.Refusal) -> Delivery.Account.Credentials
            func renew(owner: Delivery.Owner) async throws(Delivery.Refusal) -> Delivery.Account.Credentials
            func limit(owner: Delivery.Owner, allowance: Cardinal?) async throws(Delivery.Refusal) -> Delivery.Account.Limit
            func usage(owner: Delivery.Owner, from: Time.Instant, to: Time.Instant) async throws(Delivery.Refusal) -> Delivery.Usage
            func close(owner: Delivery.Owner) async throws(Delivery.Refusal) -> Delivery.Account.Closure
        }
    }
}
