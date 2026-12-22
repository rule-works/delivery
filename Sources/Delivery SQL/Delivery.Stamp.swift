package import Delivery
package import Time

extension Delivery {
    package typealias Stamp = Time.Instant.Offset<Time.Epoch.Unix, Time.Second>
}
