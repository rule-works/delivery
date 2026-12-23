public import Delivery
public import Throttle
public import Time

extension Delivery.Queue {
    public struct Context: Sendable {
        let backoff: Throttle.Backoff
        let now: @Sendable () -> Time.Instant
    }
}
