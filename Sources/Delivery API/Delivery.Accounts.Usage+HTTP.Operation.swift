public import Delivery
public import HTTP
import HTTP_Router
public import HTTP_Router_Interface
public import HTTP_Router_JSON
import IETF_RFC_9110

extension Delivery.Accounts.Usage: HTTP.Operation {
    public static var route: HTTP.Route<Input> {
        .get
        "accounts"
        \.owner
        "usage"
        HTTP.Query.moment("from")
        HTTP.Query.moment("to")
    }
}
