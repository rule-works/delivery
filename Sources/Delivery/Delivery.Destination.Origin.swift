import IETF_RFC_3986

extension Delivery.Destination {
    public struct Origin: Swift.Hashable, Swift.Sendable {
        package let text: Swift.String
    }
}

extension Delivery.Destination.Origin {
    public init(_ destination: Delivery.Destination) {
        let text = destination.uri.value
        let authority = text.firstIndex(of: "/").map { text[$0...].dropFirst(2) } ?? text[...]
        let end = authority.firstIndex { $0 == "/" || $0 == "?" || $0 == "#" } ?? text.endIndex
        self.init(text: text[..<end].lowercased())
    }
}

extension Delivery.Destination {
    public var origin: Origin { .init(self) }
}
