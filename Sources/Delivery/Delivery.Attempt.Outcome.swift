public import IETF_RFC_9110

extension Delivery.Attempt {
    public enum Outcome: Swift.Hashable, Swift.Sendable {
        case answered(status: IETF.RFC.`9110`.Status)
        case unreachable
    }
}

extension Delivery.Attempt.Outcome {
    public static func delivered(_ outcome: Self) -> Swift.Bool {
        switch outcome {
        case .answered(let status): status.isSuccessful
        case .unreachable: false
        }
    }
}
