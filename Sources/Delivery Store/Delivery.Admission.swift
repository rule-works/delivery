public import Delivery
import Delivery_SQL
public import ISO_9075_Call_Level_Interface
import SQL

extension Delivery.Admission {
    public init(_ database: some ISO.`9075`.Database) {
        self.init(
            holder: { input throws(Delivery.Refusal) in
                let found = try await database.read(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) in
                    try Delivery.Account.Record.all.holding(Delivery.Ledger.digest(of: input.token)).fetch.one(connection)
                }
                guard let found else { throw .notFound }
                return Delivery.Account(found)
            },
            account: { input throws(Delivery.Refusal) in
                let found = try await database.read(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) in
                    try Delivery.Account.Record.all.of(input.owner).fetch.one(connection)
                }
                guard let found else { throw .notFound }
                return Delivery.Account(found)
            }
        )
    }
}
