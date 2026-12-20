public import Delivery
public import Interface

extension Delivery.Dispatch {
    @Interface(inputConformances: ["Swift.Equatable", "Swift.Sendable"])
    public struct Base: Base.Interface, Sendable {
        public protocol Interface {
            var queue: Delivery.Queue { get }
            var sender: Delivery.Sender { get }
        }
    }
}
