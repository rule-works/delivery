package import Byte
import Delivery
import Delivery_Server
import HTTP
import IETF_RFC_4648
package import IETF_RFC_9110

extension Delivery.Server.Check {
    /// The line the workflow "QStash SDK" reads for each delivery that arrives.
    package struct Line: Swift.CustomStringConvertible {
        package let request: IETF.RFC.`9110`.Message.Request<[Byte]>

        package init(request: IETF.RFC.`9110`.Message.Request<[Byte]>) {
            self.request = request
        }

        package var description: Swift.String {
            let field = { (name: HTTP.Field.Name) in request.headers[name].first?.text ?? "-" }
            let body = (request.content ?? []).hex.encoded(case: .lower)
            return "delivery \(field(.init(unchecked: "Upstash-Message-Id"))) \(field(.init(unchecked: "Upstash-Signature"))) \(body)"
        }
    }
}
