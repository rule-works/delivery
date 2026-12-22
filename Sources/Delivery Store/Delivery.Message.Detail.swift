import Delivery
import Delivery_SQL

extension Delivery.Message.Detail {
    init(_ record: Delivery.Message.Record, attempts: [Delivery.Attempt.Record]) {
        self.init(message: .init(record), attempts: attempts.map(Delivery.Attempt.init))
    }
}
