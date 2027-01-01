import Byte
import Cardinal
import Delivery
import Delivery_API
import Delivery_Store
import HTTP
import HTTP_Router
import HTTP_Router_JSON
import IETF_RFC_9110
import SQLite
import SQLite_SQL
import Secret
import Standard_Library_Extensions_Test_Support
import Testing
import Time

@Suite(.hang) struct `Delivery.Refusal Tests` {
    @Test func `a database that fails is told as an unavailable service`() async throws {
        let accounts = Delivery.Accounts(
            try SQLite.Database(),
            now: { Time.Instant(secondsSinceUnixEpoch: 0) },
            secret: { .init("made") }
        )
        await #expect(throws: Delivery.Refusal.unavailable) { _ = try await accounts.limit(owner: .init("a"), allowance: nil) }
    }

    @Test func `a call that cannot be reached or read is an unavailable service`() {
        struct Broken: Swift.Error {}
        #expect(Delivery.Refusal.unreachable(Broken()) == .unavailable)
        #expect(Delivery.Refusal.unreadable(.mismatch) == .unavailable)
    }

    @Test func `a bad request that gives no reason is unreadable with none`() throws {
        var response = HTTP.Router.Response(status: .badRequest)
        let refusal = try Delivery.Refusal.refusal.parse(&response)
        #expect(refusal == .unreadable(""))
    }
}
