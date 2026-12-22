public import Delivery
public import HTTP
public import HTTP_Router
public import HTTP_Router_Interface
public import HTTP_Router_JSON
public import HTTP_Router_Reply
import IETF_RFC_9110_Additional_Status_Codes

extension Delivery.Refusal: HTTP.Failure {
    public static var refusal: HTTP.Reply.Stated<Delivery.Refusal.Reason.Codec, Delivery.Refusal> {
        .init(
            Delivery.Refusal.Reason.coder,
            reading: { stated, status in
                switch status {
                case .notFound: .notFound
                case .badRequest: .unreadable(stated?.error ?? "")
                case .conflict: .settled
                case .tooManyRequests: .exhausted
                default: .unavailable
                }
            },
            writing: { refusal in
                let status: HTTP.Status =
                    switch refusal {
                    case .notFound: .notFound
                    case .unreadable: .badRequest
                    case .settled: .conflict
                    case .exhausted: .tooManyRequests
                    case .unavailable: .serviceUnavailable
                    }
                return (status, .init(error: refusal.text))
            }
        )
    }

    public static func unreachable(_ error: any Swift.Error) -> Self { .unavailable }

    public static func unreadable(_ error: HTTP.Router.Error) -> Self { .unavailable }
}
