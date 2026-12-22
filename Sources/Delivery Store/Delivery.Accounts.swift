public import Delivery
import Delivery_SQL
public import ISO_9075_Call_Level_Interface
import SQL
public import Secret
public import Time

extension Delivery.Accounts {
    public init(
        _ database: some ISO.`9075`.Database,
        now: @escaping @Sendable () -> Time.Instant,
        secret: @escaping @Sendable () throws(Delivery.Refusal) -> Secret.Token
    ) {
        self.init(
            open: { input throws(Delivery.Refusal) in
                let moment = now()
                let credentials = Delivery.Account.Credentials(token: try secret(), signing: .init(current: .init(try secret().text), next: .init(try secret().text)))
                guard !input.owner.name.isEmpty, !credentials.token.text.isEmpty else { throw .unreadable("an account has an owner and a token") }
                let record = Delivery.Account.Record(owner: input.owner, credentials: credentials, allowance: input.allowance, opened: moment)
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
                guard !token.text.isEmpty else { throw .unreadable("an account has an owner and a token") }
                let renewed = try await database.write(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) in
                    try Delivery.Account.Record.all.of(input.owner).renew(token).returning { ($0.current, $0.next) }.fetch.one(connection)
                }
                guard let renewed else { throw .notFound }
                return .init(token: token, signing: .init(current: renewed.0, next: renewed.1))
            },
            limit: { input throws(Delivery.Refusal) in
                let changed = try await database.write(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) in
                    try Delivery.Account.Record.all.of(input.owner).limit(to: input.allowance).changed(connection)
                }
                guard changed > 0 else { throw .notFound }
                return .init(allowance: input.allowance)
            },
            usage: { input throws(Delivery.Refusal) in
                let attempts = try await database.read(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) in
                    try Delivery.Attempt.Record.all.made(from: input.from, to: input.to)
                        .of(Delivery.Message.Record.all.of(input.owner).select { $0.id })
                        .fetch.count(connection)
                }
                return Delivery.Usage(attempts: attempts)
            }
        )
    }
}
