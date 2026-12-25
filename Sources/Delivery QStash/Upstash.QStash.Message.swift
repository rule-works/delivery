public import Delivery
import IETF_RFC_3986
import IETF_RFC_9110
public import Upstash
public import Upstash_QStash

extension Upstash.QStash.Message {
    public init(_ message: Delivery.Message) {
        self.init(
            id: .init(rawValue: message.id.text),
            destination: .init(rawValue: message.destination.uri.value),
            method: message.method.rawValue,
            header: Swift.Dictionary(grouping: message.headers, by: \.name.description).mapValues { $0.map(\.value.text) },
            body: message.body,
            maxRetries: message.limit.subtract.saturating(1),
            notBefore: message.due,
            createdAt: message.accepted
        )
    }
}
