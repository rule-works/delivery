import Delivery

extension Delivery {
    enum Ledger {}
}

extension Delivery.Ledger {
    static let hold: Swift.Duration = .seconds(60)
}
