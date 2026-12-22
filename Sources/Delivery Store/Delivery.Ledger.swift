import Byte
import Delivery
import NIST_FIPS_180_4
import Time

extension Delivery {
    enum Ledger {}
}

extension Delivery.Ledger {
    static let day = 86_400

    static let hold = 60

    static func digest(of token: Swift.String) -> Swift.String {
        NIST.FIPS.`180`.`4`.SHA256.digest(token.utf8.map(Byte.init(bitPattern:))).hex
    }

    static func seconds(_ moment: Time.Instant) -> Swift.Int { Swift.Int(moment.seconds) }
}
