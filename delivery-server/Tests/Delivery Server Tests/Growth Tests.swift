import Cardinal
import Delivery
import Delivery_Store
import PostgreSQL
import PostgreSQL_SQL
import PostgreSQL_Test_Support
import SQL
import Standard_Library_Extensions_Test_Support
import Synchronization
import Testing
import Time

@Suite(.postgreSQL(), .hang)
struct `Growth Tests` {
    final class Rows: Sendable {
        // SAFETY: a Mutex, not an actor: it guards only short reads and writes from synchronous closures, none across an await.
        private let counted = Mutex<Cardinal>(0)

        func add(_ observation: SQL.Observation) { counted.withLock { $0 = $0.add.saturating(observation.rows) } }

        func read(_ ask: () async throws -> Void) async throws -> Cardinal {
            counted.withLock { $0 = 0 }
            try await ask()
            return counted.withLock { $0 }
        }
    }

    static func moment(_ seconds: Swift.Int64) -> Time.Instant { .init(secondsSinceUnixEpoch: seconds) }

    @Test
    func `more stored rows outside an answer give no more rows read`() async throws {
        let rows = Rows()
        let database = try PostgreSQL.Database(configuration: PostgreSQL.Test.Database.database.configuration, observer: { rows.add($0) })
        let store = Delivery.Store(database)
        try await Delivery.Store.install(store)
        let destination = try Delivery.Destination("https://example.com/hook")
        func messages(_ seconds: Swift.Int64, _ owner: Swift.String, _ name: Swift.String = "") -> Delivery.Messages {
            Delivery.Messages(database, owner: .init(owner), now: { Self.moment(seconds) }, name: { .init(name) })
        }
        func fail(_ owner: Swift.String, _ name: Swift.String, at seconds: Swift.Int64) async throws {
            _ = try await messages(seconds, owner, name).publish(draft: .init(destination: destination, due: Self.moment(seconds), limit: 1))
            let queue = Delivery.Queue(database, now: { Self.moment(seconds) })
            for leased in try await queue.lease(limit: 1_000, excluding: []) {
                _ = try await queue.record(message: leased.message.id, number: leased.number, outcome: .unreachable)
            }
        }
        let later = Self.moment(4_000_000_000)
        try await fail("growth", "growth_answer", at: 1_000)
        _ = try await messages(1_000, "growth", "growth_open_1").publish(draft: .init(destination: destination, due: later))
        _ = try await messages(1_000, "growth", "growth_open_2").publish(draft: .init(destination: destination, due: later))
        func measure(cancelling open: Swift.String) async throws -> [Cardinal] {
            var listed: [Swift.String] = []
            let measured = [
                try await rows.read { listed = try await messages(2_000, "growth").failed(limit: 1, after: nil).map(\.message.id.text) },
                try await rows.read { _ = try await messages(2_000, "growth").message(id: .init("growth_answer")) },
                try await rows.read { _ = try await messages(2_000, "growth").cancel(id: .init(open)) },
            ]
            #expect(listed == ["growth_answer"])
            return measured
        }
        let before = try await measure(cancelling: "growth_open_1")
        for index in 0..<20 {
            try await fail("growth", "growth_older_\(index)", at: 100)
            try await fail("growth_other", "growth_other_\(index)", at: 1_500)
        }
        let after = try await measure(cancelling: "growth_open_2")
        await database.close()
        #expect(before == after)
    }
}
