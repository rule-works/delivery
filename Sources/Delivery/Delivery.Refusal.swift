extension Delivery {
    public enum Refusal: Swift.Error, Swift.Hashable, Swift.Sendable {
        case notFound
        case unreadable(Swift.String)
        case settled
        case unavailable
        case exhausted
    }
}

extension Delivery.Refusal {
    public var text: Swift.String {
        switch self {
        case .notFound: "not found"
        case .unreadable(let reason): reason
        case .settled: "settled"
        case .exhausted: "the daily message limit is reached"
        case .unavailable: "the service is not available"
        }
    }
}
