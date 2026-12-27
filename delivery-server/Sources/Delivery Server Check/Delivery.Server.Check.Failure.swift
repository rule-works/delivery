public import Delivery
public import Delivery_Server

extension Delivery.Server.Check {
    public enum Failure: Swift.Error, Swift.Equatable {
        case missing(Swift.String)
        case unserved(Swift.String)
    }
}
