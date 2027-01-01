public import Cardinal
public import Interface
internal import Time

extension Delivery {
    @Interface(inputConformances: ["Swift.Equatable", "Swift.Sendable"])
    public struct Queue: Queue.Interface, Sendable {
        public static var hold: Swift.Duration { .seconds(60) }

        public static var retention: Swift.Duration { .seconds(30 * Time.Conversion.Seconds.day) }

        public protocol Interface {
            func lease(limit: Cardinal, excluding origins: [Delivery.Destination.Origin]) async throws(Delivery.Refusal) -> [Delivery.Message.Leased]
            func record(message: Delivery.Message.ID, number: Cardinal, outcome: Delivery.Attempt.Outcome) async throws(Delivery.Refusal) -> Delivery.Attempt
            func purge(limit: Cardinal) async throws(Delivery.Refusal) -> Cardinal
        }
    }
}
