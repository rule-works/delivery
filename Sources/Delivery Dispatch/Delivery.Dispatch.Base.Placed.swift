import Delivery

extension Delivery.Dispatch.Base {
    struct Placed: Sendable {
        let place: Swift.Int
        let result: Swift.Result<Delivery.Attempt, Delivery.Refusal>
    }
}
