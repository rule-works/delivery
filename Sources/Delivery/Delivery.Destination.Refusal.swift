extension Delivery.Destination {
    public enum Refusal: Swift.Error, Swift.Hashable {
        case unreadable
        case scheme
        case host
        case unreachable
    }
}
