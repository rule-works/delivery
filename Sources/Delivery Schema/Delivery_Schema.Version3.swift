import SQL
import SQL_Macros

extension Delivery_Schema {
    enum Version3 {}
}

extension Delivery_Schema.Version3 {
    static var statements: [SQL.Expression<Void>] {
        [
            #sql(
                """
                CREATE TABLE "spent" (
                    "owner" TEXT NOT NULL,
                    "at" BIGINT NOT NULL
                )
                """,
                as: Void.self
            ),
            #sql(#"CREATE INDEX "spentByOwner" ON "spent" ("owner", "at")"#, as: Void.self),
            #sql(#"CREATE INDEX "messagesByCancelled" ON "messages" ("cancelled")"#, as: Void.self),
            #sql(#"CREATE INDEX "messagesByLease" ON "messages" ("lease")"#, as: Void.self),
        ]
    }
}
