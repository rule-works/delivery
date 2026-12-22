package import Delivery
import Upstash
package import Upstash_QStash

extension Upstash.QStash.Signature.Key {
    package init(_ key: Delivery.Account.Signing.Key) {
        self.init(rawValue: key.text)
    }
}
