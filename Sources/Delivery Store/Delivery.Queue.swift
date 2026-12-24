public import Delivery
public import Throttle

extension Delivery.Queue {
    public static let backoff: Throttle.Backoff = {
        do throws(Throttle.Error) {
            return try Throttle.Backoff(first: .seconds(10), ceiling: .seconds(3600))
        } catch {
            preconditionFailure("the first wait of ten seconds is above zero, and the ceiling of an hour is not below it")
        }
    }()
}
