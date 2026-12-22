import Cardinal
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
                    try Delivery.Ledger.Detail(id: input.id, owner: owner).run(connection)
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
                    let attempts = try Delivery.Attempt.Record.history(of: message.select { $0.id }, limit: cancelled.attempts)
                        .fetch.all(connection, maximum: Cardinal(Swift.UInt(clamping: cancelled.attempts)))
                    return (Delivery.Message.Detail(message: .init(cancelled), attempts: attempts.map(Delivery.Attempt.init)), true)
                }
                guard let cancelled else { throw exists ? .settled : .notFound }
                return cancelled
            },
            failed: { input throws(Delivery.Refusal) in
                try await database.read(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) -> [Delivery.Message.Detail] in
                    let (limit, skip) = (Swift.Int(clamping: input.limit), Swift.Int(clamping: input.skip))
                    let page = Delivery.Message.Record.page(of: owner, limit: limit, skip: skip)
                    let records = try Delivery.Message.Record.failures(of: owner, limit: limit, skip: skip).fetch.all(connection, maximum: input.limit)
                    let attempted = try Delivery.Message.Record.attempted(page).fetch.one(connection)?.flatMap { $0 } ?? 0
                    let made = try Delivery.Attempt.Record.history(of: page).fetch.all(connection, maximum: Cardinal(Swift.UInt(clamping: attempted)))
                    let attempts = Swift.Dictionary(grouping: made, by: \.message)
                    return records.map { Delivery.Message.Detail(message: .init($0), attempts: (attempts[$0.id] ?? []).map(Delivery.Attempt.init)) }
                }
            },
            resend: { input throws(Delivery.Refusal) in
                let (moment, id) = (now(), try name())
                return try await database.write(lifting: Delivery.Refusal.self) { connection throws(Delivery.Refusal) -> Delivery.Message in
                    let detail = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
                        try Delivery.Ledger.Detail(id: input.id, owner: owner).run(connection)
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
