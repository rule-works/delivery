public import IETF_RFC_9110

extension Delivery.Attempt {
    public enum Outcome: Swift.Hashable, Swift.Sendable {
        case answered(status: IETF.RFC.`9110`.Status)
        case unreachable
    }
}

extension Delivery.Attempt.Outcome {
    package static let successes: Swift.Range<Swift.Int> = 200..<300

    public static func delivered(_ outcome: Self) -> Swift.Bool {
        switch outcome {
        case .answered(let status): successes.contains(status.code)
        case .unreachable: false
        }
    }
}
