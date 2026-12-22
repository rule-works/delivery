public import Throttle

extension Delivery {
    public enum Backoff {}
}

extension Delivery.Backoff {
    public static let standard: Throttle.Backoff = {
        do throws(Throttle.Error) {
            return try Throttle.Backoff(first: .seconds(10), ceiling: .seconds(3600))
        } catch {
            preconditionFailure()
        }
    }()
}
