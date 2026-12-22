public import Cardinal
public import Interface

extension Delivery {
    @Interface(inputConformances: ["Swift.Equatable", "Swift.Sendable"])
    public struct Messages: Messages.Interface, Sendable {
        public protocol Interface {
            func publish(draft: Delivery.Message.Draft) async throws(Delivery.Refusal) -> Delivery.Message
            func message(id: Delivery.Message.ID) async throws(Delivery.Refusal) -> Delivery.Message.Detail
            func cancel(id: Delivery.Message.ID) async throws(Delivery.Refusal) -> Delivery.Message.Detail
            func failed(limit: Cardinal, after: Delivery.Message.ID?) async throws(Delivery.Refusal) -> [Delivery.Message.Detail]
            func resend(id: Delivery.Message.ID) async throws(Delivery.Refusal) -> Delivery.Message
        }
    }
}
