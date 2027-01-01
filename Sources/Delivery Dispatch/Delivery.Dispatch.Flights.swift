import Cardinal
import Delivery

extension Delivery.Dispatch {
    struct Flights {
        private(set) var count: Cardinal = 0
        private var held: [Delivery.Destination.Origin: Cardinal] = [:]
    }
}

extension Delivery.Dispatch.Flights {
    static let share: Cardinal = 4

    static func full(_ flights: Self) -> [Delivery.Destination.Origin] {
        flights.held.filter { $0.value >= share }.map(\.key)
    }

    static func start(_ flights: inout Self, to origin: Delivery.Destination.Origin) {
        flights.count = flights.count.add.saturating(.one)
        flights.held[origin, default: 0] = flights.held[origin, default: 0].add.saturating(.one)
    }

    static func end(_ flights: inout Self, to origin: Delivery.Destination.Origin) -> Swift.Bool {
        let before = flights.held[origin, default: 0]
        let left = before.subtract.saturating(.one)
        flights.count = flights.count.subtract.saturating(.one)
        flights.held[origin] = left > 0 ? left : nil
        return left < share && before >= share
    }
}
