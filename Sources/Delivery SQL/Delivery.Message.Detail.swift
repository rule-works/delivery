package import Delivery

extension Delivery.Message.Detail {
    package init(_ record: Delivery.Message.Record, attempts: [Delivery.Attempt.Record]) {
        self.init(message: .init(record), attempts: attempts.map(Delivery.Attempt.init))
    }
}
