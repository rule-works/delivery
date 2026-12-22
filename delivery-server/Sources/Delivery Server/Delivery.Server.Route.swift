import Coder
import Delivery
import Delivery_API
import Delivery_QStash
import HTTP
import HTTP_Router
import HTTP_Router_Interface
import Optic
import Optic_Prism_Macro
import Upstash
import Upstash_QStash

extension Delivery.Server {
    @Prisms
    enum Route {
        case publishing(Upstash.QStash.API.Call)
        case selling(Delivery.Accounts.Call)
    }
}

extension Delivery.Server.Route: HTTP.Routable {
    static var router: some HTTP.Router.`Protocol`<Self> {
        Optic.Case.Coder(Self.prisms.publishing, absent: .mismatch) {
            Upstash.QStash.API.router
        }
        Optic.Case.Coder(Self.prisms.selling, absent: .mismatch) {
            Delivery.Accounts.router
        }
    }
}
