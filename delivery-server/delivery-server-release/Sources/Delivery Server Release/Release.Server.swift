public import Clever_Cloud
public import Release_Server

extension Release.Server {
    public static var delivery: Release.Server {
        get throws(Release.Server.Cause) {
            do {
                return Release.Server(
                    product: "delivery-server",
                    repository: try IETF.RFC.`3986`.URI("https://github.com/rule-works/delivery.git"),
                    image: try OCI.Distribution.Reference("ghcr.io/rule-codes/delivery-server"),
                    health: try IETF.RFC.`3986`.URI("https://delivery.rule.codes/health"),
                    toolchain: try .static644,
                    platform: try OCI.Image.Platform("linux/amd64"),
                    database: try .delivery,
                    folder: "delivery-server",
                    check: try .delivery
                )
            } catch {
                throw Release.Server.Cause("\(error)")
            }
        }
    }
}

extension Clever.Cloud.Application {
    public static let deliveryProduction = Clever.Cloud.Application(id: "app_192124ef-3f0f-4ccc-8344-1095c80654f9", name: "delivery-production")
}
