package import SQL
import SQL_Macros

extension Delivery_Schema {
    package enum Version1 {}
}

extension Delivery_Schema.Version1 {
    static var statements: [SQL.Expression<Void>] {
        [
            #sql(
                """
                CREATE TABLE "messages" (
                    "id" TEXT NOT NULL PRIMARY KEY,
                    "owner" TEXT NOT NULL,
                    "destination" TEXT NOT NULL,
                    "method" TEXT NOT NULL,
                    "headers" TEXT NOT NULL,
                    "body" TEXT NOT NULL,
                    "due" BIGINT NOT NULL,
                    "attempts" BIGINT NOT NULL,
                    "accepted" BIGINT NOT NULL,
                    "cancelled" BIGINT,
                    "lease" BIGINT NOT NULL
                )
                """,
                as: Void.self
            ),
            #sql(
                """
                CREATE INDEX "messagesByOwner" ON "messages" ("owner")
                """,
                as: Void.self
            ),
            #sql(
                """
                CREATE INDEX "messagesByDue" ON "messages" ("due")
                """,
                as: Void.self
            ),
            #sql(
                """
                CREATE TABLE "attempts" (
                    "message" TEXT NOT NULL,
                    "number" BIGINT NOT NULL,
                    "at" BIGINT NOT NULL,
                    "status" BIGINT,
                    "next" BIGINT,
                    PRIMARY KEY ("message", "number")
                )
                """,
                as: Void.self
            ),
            #sql(
                """
                CREATE INDEX "attemptsByAt" ON "attempts" ("at")
                """,
                as: Void.self
            ),
            #sql(
                """
                CREATE TABLE "accounts" (
                    "owner" TEXT NOT NULL PRIMARY KEY,
                    "token" TEXT NOT NULL UNIQUE,
                    "current" TEXT NOT NULL,
                    "next" TEXT NOT NULL,
                    "allowance" BIGINT,
                    "opened" BIGINT NOT NULL
                )
                """,
                as: Void.self
            ),
        ]
    }
}

extension Delivery_Schema.Version1 {
    package static func message(_ id: Swift.String, of owner: Swift.String, headers: Swift.String, body: Swift.String) -> SQL.Expression<Void> {
        #sql(
            #"""
            INSERT INTO "messages" ("id", "owner", "destination", "method", "headers", "body", "due", "attempts", "accepted", "cancelled", "lease")
            VALUES (\#(bind: id), \#(bind: owner), 'https://example.com/hook', 'POST', \#(bind: headers), \#(bind: body), 50, 4, 40, NULL, 0)
            """#,
            as: Void.self
        )
    }
}
