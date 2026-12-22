public import Cardinal
import Coder
public import Delivery
public import HTTP
public import HTTP_Router

extension Delivery.Accounts {
    public static var allowance: some HTTP.Router.`Protocol`<Cardinal?> {
        HTTP.Query.Field<Cardinal>.Optional("allowance")
    }
}
