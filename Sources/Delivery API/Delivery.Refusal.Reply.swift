public import Coder
public import Delivery
public import HTTP
public import HTTP_Router
import HTTP_Router_JSON
public import IETF_RFC_9110
import IETF_RFC_9110_Additional_Status_Codes
import JSON

extension Delivery.Refusal {
    public struct Reply: Swift.Sendable {
        public init() {}
    }
}

extension Delivery.Refusal.Reply: Coding {
    public typealias Input = HTTP.Router.Response

    public typealias Output = Delivery.Refusal

    public typealias Buffer = HTTP.Router.Response

    public typealias Failure = HTTP.Router.Error

    public typealias Body = Never

    public func parse(_ input: inout HTTP.Router.Response) throws(HTTP.Router.Error) -> Delivery.Refusal {
        guard input.status.isClientError || input.status.isServerError else { throw .mismatch }
        let stated: Delivery.Refusal.Reason?
        do throws(JSON.Error) {
            stated = try input.content.map { content throws(JSON.Error) in try Delivery.Refusal.Reason.coder.parse(content.span) }
        } catch {
            stated = nil
        }
        input.content = nil
        return switch input.status {
        case .notFound: .notFound
        case .badRequest: .unreadable(stated?.error ?? "")
        case .conflict: .settled
        case .tooManyRequests: .exhausted
        default: .unavailable
        }
    }

    public func serialize(_ output: Delivery.Refusal, into buffer: inout HTTP.Router.Response) throws(HTTP.Router.Error) {
        let text: Swift.String
        switch output {
        case .notFound: (buffer.status, text) = (.notFound, "not found")
        case .unreadable(let reason): (buffer.status, text) = (.badRequest, reason)
        case .settled: (buffer.status, text) = (.conflict, "settled")
        case .exhausted: (buffer.status, text) = (.tooManyRequests, "the daily message limit is reached")
        case .unavailable: (buffer.status, text) = (.serviceUnavailable, "the service is not available")
        }
        try HTTP.Reply.JSON(Delivery.Refusal.Reason.coder).serialize(.init(error: text), into: &buffer)
    }
}

extension Delivery.Refusal.Reply: Swift.Equatable {}
extension Delivery.Refusal.Reply: Swift.Hashable {}
