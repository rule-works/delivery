public import Delivery
import Delivery_SQL
public import ISO_9075_Call_Level_Interface
import SQL
public import Time

extension Delivery.Messages {
    public init(
        _ database: some ISO.`9075`.Database,
        owner: Delivery.Owner,
        now: @escaping @Sendable () -> Time.Instant,
        name: @escaping @Sendable () throws(Delivery.Refusal) -> Delivery.Message.ID
    ) {
        self.init(
            publish: { input throws(Delivery.Refusal) in
                let (moment, id) = (now(), try name())
                guard input.draft.limit >= 1 else { throw .unreadable("a message has at least one attempt") }
                return try await database.write(lifting: Delivery.Refusal.self) { connection throws(Delivery.Refusal) in
                    try Self.publish(input.draft, id: id, owner: owner, moment: moment, connection)
                }
            },
            message: { input throws(Delivery.Refusal) in
                let detail = try await database.read(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) in
                    try Delivery.Ledger.detail(of: input.id, owner: owner, connection)
                }
                guard let detail else { throw .notFound }
                return detail
            },
            cancel: { input throws(Delivery.Refusal) in
                let moment = now()
                let (cancelled, exists) = try await database.write(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) -> (Delivery.Message.Detail?, Swift.Bool) in
                    let message = Delivery.Message.Record.all.of(input.id).of(owner)
                    guard let cancelled = try message.open().cancel(at: Delivery.Ledger.seconds(moment)).returning({ $0 }).fetch.one(connection) else {
                        return (nil, try message.fetch.exists(connection))
                    }
                    let attempts = try Delivery.Attempt.Record.all.of(message.select { $0.id }).order { $0.number }.limit(cancelled.attempts).fetch.all(connection)
                    return (Delivery.Message.Detail(message: .init(cancelled), attempts: attempts.map(Delivery.Attempt.init)), true)
                }
                guard let cancelled else { throw exists ? .settled : .notFound }
                return cancelled
            },
            failed: { input throws(Delivery.Refusal) in
                try await database.read(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) -> [Delivery.Message.Detail] in
                    let newest = Delivery.Message.Record.all.of(owner).failed().order { ($0.latest.desc(), $0.id.desc()) }
                    let page = newest.limit(Swift.Int(clamping: input.limit)).offset(Swift.Int(clamping: input.skip)).select { $0.id }
                    let records = try newest.limit(Swift.Int(clamping: input.limit)).offset(Swift.Int(clamping: input.skip)).fetch.all(connection)
                    let made = try Delivery.Attempt.Record.all.of(page).order { ($0.message, $0.number) }
                        .limit(Delivery.Message.Record.where { $0.id.in(page) }.select { $0.attempts.sum() } ?? 0)
                        .fetch.all(connection)
                    let attempts = Swift.Dictionary(grouping: made, by: \.message)
                    return records.map { Delivery.Message.Detail(message: .init($0), attempts: (attempts[$0.id] ?? []).map(Delivery.Attempt.init)) }
                }
            },
            resend: { input throws(Delivery.Refusal) in
                let (moment, id) = (now(), try name())
                return try await database.write(lifting: Delivery.Refusal.self) { connection throws(Delivery.Refusal) -> Delivery.Message in
                    let detail = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
                        try Delivery.Ledger.detail(of: input.id, owner: owner, connection)
                    }
                    guard let detail else { throw .notFound }
                    guard case .failed = detail.standing else { throw .settled }
                    let draft = Delivery.Message.Draft(
                        destination: detail.message.destination,
                        method: detail.message.method,
                        headers: detail.message.headers,
                        body: detail.message.body,
                        due: nil,
                        limit: detail.message.limit
                    )
                    return try Self.publish(draft, id: id, owner: owner, moment: moment, connection)
                }
            }
        )
    }

    private static func publish(
        _ draft: Delivery.Message.Draft,
        id: Delivery.Message.ID,
        owner: Delivery.Owner,
        moment: Time.Instant,
        _ connection: borrowing some ISO.`9075`.Connection & ~Copyable & ~Escapable
    ) throws(Delivery.Refusal) -> Delivery.Message {
        guard try !Delivery.Ledger.Exhausted(owner: owner, moment: moment).run(connection) else { throw .exhausted }
        let message = Delivery.Message(
            id: id,
            destination: draft.destination,
            method: draft.method,
            headers: draft.headers,
            body: draft.body,
            due: Swift.max(draft.due ?? moment, moment),
            limit: draft.limit,
            accepted: moment,
            cancelled: nil
        )
        let kept = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
            try Delivery.Message.Record.insert {
                Delivery.Message.Record(message, of: owner)
            } existing: {
                $0.id
            }.changed(connection)
        }
        guard kept > 0 else { throw .unavailable }
        return message
    }
}
