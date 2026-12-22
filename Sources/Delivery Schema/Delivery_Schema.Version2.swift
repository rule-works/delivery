import Byte
import IETF_RFC_4648
import ISO_9075_Call_Level_Interface
import SQL
import SQL_Macros

extension Delivery_Schema {
    enum Version2 {}
}

extension Delivery_Schema.Version2 {
    static let page: Cardinal = 20

    static func up(_ connection: borrowing some ISO.`9075`.Connection & ~Copyable & ~Escapable) throws(ISO.`9075`.Error) {
        for statement in before { try statement.execute(connection) }
        var last = ""
        while true {
            let bodies = try #sql(
                #"SELECT "id", "body" FROM "messages1" WHERE "id" > \#(bind: last) ORDER BY "id" LIMIT \#(raw: page)"#,
                as: (Swift.String, Swift.String).self
            )
            .fetch.all(connection, maximum: page)
            for (id, body) in bodies { try moving(id, body: [Byte](base64Encoded: body) ?? []).execute(connection) }
            guard Cardinal(Swift.UInt(bodies.count)) == page, let end = bodies.last else { break }
            last = end.0
        }
        for statement in after { try statement.execute(connection) }
    }

    static func moving(_ id: Swift.String, body: [Byte]) -> SQL.Expression<Void> {
        #sql(
            #"""
            INSERT INTO "messages" ("id", "owner", "destination", "method", "headers", "body", "due", "attempts", "accepted", "cancelled", "lease")
            SELECT "id", "owner", "destination", "method", "headers", \#(ISO.`9075`.Value.blob(body)), "due", "attempts", "accepted", "cancelled", "lease"
            FROM "messages1" WHERE "id" = \#(bind: id)
            """#,
            as: Void.self
        )
    }

    static var before: [SQL.Expression<Void>] {
        [
            #sql(#"ALTER TABLE "messages" RENAME TO "messages1""#, as: Void.self),
            #sql(#"DROP INDEX "messagesByOwner""#, as: Void.self),
            #sql(#"DROP INDEX "messagesByDue""#, as: Void.self),
            #sql(
                """
                CREATE TABLE "messages" (
                    "id" TEXT NOT NULL PRIMARY KEY,
                    "owner" TEXT NOT NULL,
                    "destination" TEXT NOT NULL,
                    "method" TEXT NOT NULL,
                    "headers" TEXT NOT NULL,
                    "body" \(ISO.`9075`.Keyword.binaryLargeObject) NOT NULL,
                    "due" BIGINT NOT NULL,
                    "attempts" BIGINT NOT NULL,
                    "accepted" BIGINT NOT NULL,
                    "cancelled" BIGINT,
                    "lease" BIGINT NOT NULL
                )
                """,
                as: Void.self
            ),
        ]
    }

    static var after: [SQL.Expression<Void>] {
        [
            #sql(#"DROP TABLE "messages1""#, as: Void.self),
            #sql(#"CREATE INDEX "messagesByOwner" ON "messages" ("owner")"#, as: Void.self),
            #sql(#"CREATE INDEX "messagesByDue" ON "messages" ("due")"#, as: Void.self),
        ]
    }
}
