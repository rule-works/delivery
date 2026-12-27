import Delivery_Server_Release
import Release_Server
import Testing

@Suite
struct `Release.Server.Database Tests` {
    @Test
    func `the release states the server's database, and the check migrates by the same variable`() throws {
        let server = try Release.Server.delivery
        let database = try #require(server.database)
        #expect(database.addon == "delivery-production-db")
        #expect(database.schemas.map(\.name) == ["public"])
        #expect(database.variable == server.check?.variable)
        #expect(database.migrating == ["--migrate"])
    }

    @Test
    func `the backups lie in the product's own folder under the home folder`() throws {
        #expect(try Release.Server.Database.delivery.backup == "Library/Application Support/delivery/backup")
    }
}
