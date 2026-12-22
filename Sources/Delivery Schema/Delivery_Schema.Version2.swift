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

    static var ids: SQL.Expression<Swift.String> {
        #sql(#"SELECT "id" FROM "messages1" ORDER BY "id""#, as: Swift.String.self)
    }

    static func bodies(from first: Swift.String, to last: Swift.String) -> SQL.Expression<(Swift.String, Swift.String)> {
        #sql(
            #"SELECT "id", "body" FROM "messages1" WHERE "id" >= \#(bind: first) AND "id" <= \#(bind: last)"#,
            as: (Swift.String, Swift.String).self
        )
    }

    static func moving(_ id: Swift.String, body: Swift.String) -> SQL.Expression<Void> {
        #sql(
            #"""
            INSERT INTO "messages" ("id", "owner", "destination", "method", "headers", "body", "due", "attempts", "accepted", "cancelled", "lease")
            SELECT "id", "owner", "destination", "method", "headers", \#(ISO.`9075`.Value.blob([Byte](base64Encoded: body) ?? [])), "due", "attempts", "accepted", "cancelled", "lease"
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
