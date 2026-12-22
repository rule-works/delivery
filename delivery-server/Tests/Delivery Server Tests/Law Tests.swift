import Delivery
import Delivery_Store
import Delivery_Test_Support
import PostgreSQL
import PostgreSQL_SQL
import PostgreSQL_Test_Support
import Testing

@Suite(.postgreSQL(), .timeLimit(.minutes(2)))
struct `Law Tests` {
    @Test
    func `delivery keeps its laws on PostgreSQL`() async throws {
        let violations = try await Delivery.Laws.violations(of: Delivery.Store(PostgreSQL.Test.Database.database))
        #expect(violations == [])
    }
}
