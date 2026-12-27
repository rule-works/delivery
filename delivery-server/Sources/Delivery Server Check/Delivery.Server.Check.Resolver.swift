import Byte
import Delivery
import Delivery_Server
public import Domain_Name_System
import IP_Address

extension Delivery.Server.Check {
    struct Resolver {}
}

extension Delivery.Server.Check.Resolver: DNS.Resolver.`Protocol` {
    func resolve(_ query: DNS.Query) async throws(Never) -> [IP.Address] {
        [.v4(IETF.RFC.`791`.IPv4.Address(Byte(bitPattern: 93), Byte(bitPattern: 184), Byte(bitPattern: 215), Byte(bitPattern: 14)))]
    }
}
