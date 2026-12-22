public import Delivery
import IETF_RFC_9110
import IETF_RFC_9110_Additional_Status_Codes
public import Upstash
public import Upstash_QStash

extension Upstash.QStash.Failure {
    public init(_ refusal: Delivery.Refusal) {
        self =
            switch refusal {
            case .notFound, .settled: .refused(Upstash.QStash.Error(error: "message not found"), .notFound)
            case .unreadable: .refused(Upstash.QStash.Error(error: refusal.text), .badRequest)
            case .exhausted: .refused(Upstash.QStash.Error(error: refusal.text), .tooManyRequests)
            case .unavailable: .refused(Upstash.QStash.Error(error: refusal.text), .serviceUnavailable)
            }
    }
}
