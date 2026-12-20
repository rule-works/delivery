public import Delivery
import Delivery_SQL
public import ISO_9075_Call_Level_Interface
import SQL
public import Time

extension Delivery.Accounts {
    public init(
        _ database: some ISO.`9075`.Database,
        now: @escaping @Sendable () -> Time.Instant,
        secret: @escaping @Sendable () throws(Delivery.Refusal) -> Swift.String
    ) {
        self.init(
            open: { input throws(Delivery.Refusal) in
                let moment = now()
                let credentials = Delivery.Account.Credentials(token: try secret(), signing: .init(current: try secret(), next: try secret()))
                guard !input.owner.name.isEmpty, !credentials.token.isEmpty else { throw .unreadable("an account has an owner and a token") }
                let record = Delivery.Account.Record(
                    owner: input.owner,
                    token: Delivery.Ledger.digest(of: credentials.token),
                    signing: credentials.signing,
                    allowance: input.allowance,
                    opened: Delivery.Ledger.seconds(moment)
                )
                let opened = try await database.write(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) in
                    try Delivery.Account.Record.insert {
                        record
                    } existing: {
                        $0.owner
                    }.changed(connection)
                }
                guard opened > 0 else { throw .unreadable("the account exists") }
                return credentials
            },
            renew: { input throws(Delivery.Refusal) in
                let token = try secret()
                guard !token.isEmpty else { throw .unreadable("an account has an owner and a token") }
                let renewed = try await database.write(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) in
                    try Delivery.Account.Record.all.of(input.owner).renew(Delivery.Ledger.digest(of: token)).returning { $0 }.fetch.one(connection)
                }
                guard let renewed else { throw .notFound }
                return .init(token: token, signing: Delivery.Account(renewed).signing)
            },
            limit: { input throws(Delivery.Refusal) in
                let changed = try await database.write(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) in
                    try Delivery.Account.Record.all.of(input.owner).limit(to: input.allowance).changed(connection)
                }
                guard changed > 0 else { throw .notFound }
                return .init(allowance: input.allowance)
            },
            usage: { input throws(Delivery.Refusal) in
                let start = Delivery.Ledger.seconds(input.from)
                let end = Delivery.Ledger.seconds(input.to)
                let attempts = try await database.read(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) in
                    try Delivery.Attempt.Record.all.made(from: start, to: end)
                        .of(Delivery.Message.Record.all.of(input.owner).select { $0.id })
                        .fetch.count(connection)
                }
                return Delivery.Usage(attempts: attempts)
            }
        )
    }
}
