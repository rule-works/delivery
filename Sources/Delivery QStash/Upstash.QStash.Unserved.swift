public import Cardinal
public import HTTP
public import IETF_RFC_9110
public import Time
public import Upstash
public import Upstash_QStash

extension Upstash.QStash {
    public enum Unserved {}
}

extension Upstash.QStash.Unserved {
    public static let options: Swift.Set<Swift.String> = [
        "callback", "failure-callback", "deduplication-id", "content-based-deduplication", "retry-delay", "timeout",
        "flow-control-key", "flow-control-value", "label", "redact-fields", "cron", "schedule-id",
    ]

    public static let served: Swift.Set<IETF.RFC.`9110`.Method> = [.get, .post, .put, .patch, .delete]

    public static let retries: Cardinal = 100

    public static let delay: Cardinal = 31_536_000

    public static let moment = Time.Instant(secondsSinceUnixEpoch: 253_402_300_799)

    public static let families: [Swift.String] = ["callback-", "failure-callback-"]

    public static func first(in options: [HTTP.Field]) -> Swift.String? {
        for field in options {
            let name = field.name.description.lowercased()
            if Self.options.contains(name) || families.contains(where: name.hasPrefix) {
                return Upstash.QStash.Header.prefix + field.name.description
            }
        }
        return nil
    }
}
