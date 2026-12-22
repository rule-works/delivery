import Delivery
import Testing

@Suite struct `Delivery.Destination Tests` {
    static func refusal(_ text: Swift.String) -> Delivery.Destination.Refusal? {
        do throws(Delivery.Destination.Refusal) {
            _ = try Delivery.Destination(text)
            return nil
        } catch {
            return error
        }
    }

    @Test func `a public address is a destination`() {
        #expect(Self.refusal("https://example.com/hook?a=b") == nil)
        #expect(Self.refusal("http://93.184.216.34:8080/") == nil)
        #expect(Self.refusal("https://[2606:2800:220:1:248:1893:25c8:1946]/") == nil)
    }

    @Test func `another scheme and a missing host are refused`() {
        #expect(Self.refusal("ftp://example.com/") == .scheme)
        #expect(Self.refusal("example.com/hook") == .scheme)
        #expect(Self.refusal("https:///hook") == .host)
        #expect(Self.refusal("https://exa mple.com") == .unreadable)
    }

    @Test func `this machine, private networks, a name that never resolves and an address with user information are refused`() {
        for text in [
            "http://localhost/", "https://app.LOCALHOST:8443/", "http://127.0.0.1/", "http://10.1.2.3/", "http://192.168.1.1/", "http://172.16.0.9/", "http://169.254.169.254/latest",
            "http://0.0.0.0/", "http://[::1]/", "http://[fd00::1]/", "http://[fe80::1]/", "http://[::ffff:10.0.0.1]/",
            "https://user:password@example.com/", "https://host.invalid/",
        ] {
            #expect(Self.refusal(text) == .unreachable, "\(text)")
        }
    }
}
