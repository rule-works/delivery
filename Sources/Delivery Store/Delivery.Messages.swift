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
                    guard try message.open().cancel(at: moment).changed(connection) > 0 else {
                        return (nil, try message.fetch.exists(connection))
                    }
                    return (try Delivery.Ledger.Detail(id: input.id, owner: owner).run(connection), true)
                }
                guard let cancelled else { throw exists ? .settled : .notFound }
                return cancelled
            },
            failed: { input throws(Delivery.Refusal) in
                let listed = try await database.read(as: Delivery.Refusal.self) { connection throws(ISO.`9075`.Error) -> [Delivery.Message.Detail]? in
                    if let last = input.after {
                        guard try Delivery.Message.Record.all.of(last).of(owner).failed().fetch.exists(connection) else { return nil }
                    }
                    let page = Delivery.Message.Record.failures(of: owner, after: input.after, limit: input.limit)
                    let records = try page.fetch.all(connection, maximum: input.limit)
                    let ids = page.select { $0.id }
                    let count = try Delivery.Attempt.Record.all.of(ids).fetch.count(connection)
                    let made = try Delivery.Attempt.Record.history(of: ids).fetch.all(connection, maximum: count)
                    let attempts = Swift.Dictionary(grouping: made, by: \.message)
                    return records.map { record in
                        let own = if let found = attempts[record.id] { found } else { [Delivery.Attempt.Record]() }
                        return Delivery.Message.Detail(record, attempts: own)
                    }
                }
                guard let listed else { throw .notFound }
                return listed
            },
            resend: { input throws(Delivery.Refusal) in
                let (moment, id) = (now(), try name())
                return try await database.write(lifting: Delivery.Refusal.self) { connection throws(Delivery.Refusal) -> Delivery.Message in
                    let (failed, exists) = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
                        let message = Delivery.Message.Record.all.of(input.id).of(owner)
                        let failed = try message.failed().fetch.one(connection)
                        let exists = try message.fetch.exists(connection)
                        return (failed, exists)
                    }
                    guard let failed else { throw exists ? .settled : .notFound }
                    let message = Delivery.Message(failed)
                    let draft = Delivery.Message.Draft(
                        destination: message.destination,
                        method: message.method,
                        headers: message.headers,
                        body: message.body,
                        due: nil,
                        limit: message.limit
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
        let exhausted = try Delivery.Refusal.database { () throws(ISO.`9075`.Error) in
            try Delivery.Ledger.Exhausted(owner: owner, moment: moment).run(connection)
        }
        guard !exhausted else { throw .exhausted }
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
