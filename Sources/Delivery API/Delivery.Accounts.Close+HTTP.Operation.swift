public import Delivery
public import HTTP
import HTTP_Router
public import HTTP_Router_Interface
public import HTTP_Router_JSON
import IETF_RFC_9110

extension Delivery.Accounts.Close: HTTP.Operation {
    public static var route: HTTP.Route<Input> {
        .delete
        "accounts"
        \.owner
    }
}
