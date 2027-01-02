public import Delivery
public import Delivery_Dispatch
public import SQL_Test_Support

extension Delivery.Laws {
    public static func violations(
        of messages: Delivery.Messages,
        to destination: Delivery.Destination
    ) async throws(Delivery.Refusal) -> [SQL_Test_Support::Laws.Violation] {
        let laws = SQL_Test_Support::Laws.Collector()

        let published = try await messages.publish(draft: .init(destination: destination, limit: 2))
        laws.expect("a published message goes where its draft says", published.destination, destination)

        let kept = try await messages.message(id: published.id)
        laws.expect("a published message reads back as it was accepted", kept.message, published)
        laws.expect("a published message has no attempt yet", kept.attempts, [])

        let cancelled = try await messages.cancel(id: published.id)
        let stands =
            switch cancelled.standing {
            case .cancelled: true
            case .waiting, .delivered, .failed: false
            }
        laws.expect("a cancelled message stands as cancelled", stands, true)
        laws.expect("a cancelled message reads back as the cancellation said", try await messages.message(id: published.id), cancelled)
        laws.expect("a cancelled message is not listed as failed", try await messages.failed(limit: 100, after: nil).contains { $0.message.id == published.id }, false)

        laws.expect(
            "a message that is not kept is not found",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages.message(id: .init("law_unknown")) },
            "notFound"
        )
        laws.expect(
            "a message that is not kept cannot be cancelled",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages.cancel(id: .init("law_unknown")) },
            "notFound"
        )
        return laws.violations
    }

    public static func violations(
        of queue: Delivery.Queue,
        messages: Delivery.Messages,
        to destination: Delivery.Destination
    ) async throws(Delivery.Refusal) -> [SQL_Test_Support::Laws.Violation] {
        let laws = SQL_Test_Support::Laws.Collector()

        let published = try await messages.publish(draft: .init(destination: destination, limit: 1))
        let leased = try await queue.lease(limit: 100, excluding: []).filter { $0.message.id == published.id }
        laws.expect("a due message is leased for its first attempt", leased.map(\.number), [1])
        laws.expect("a leased message is not leased again while it is held", try await queue.lease(limit: 100, excluding: []).contains { $0.message.id == published.id }, false)

        let attempt = try await queue.record(message: published.id, number: 1, outcome: .answered(status: 200))
        laws.expect("a recorded attempt is of the message it was recorded for", attempt.message, published.id)
        laws.expect("a recorded attempt keeps its outcome", attempt.outcome, .answered(status: 200))
        laws.expect("a recorded attempt is kept with its message", try await messages.message(id: published.id).attempts, [attempt])

        laws.expect(
            "an attempt of a message that is not kept is not found",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await queue.record(message: .init("law_unknown"), number: 1, outcome: .unreachable) },
            "notFound"
        )
        return laws.violations
    }

    public static func violations(
        of accounts: Delivery.Accounts,
        admission: Delivery.Admission,
        owner: Delivery.Owner
    ) async throws(Delivery.Refusal) -> [SQL_Test_Support::Laws.Violation] {
        let laws = SQL_Test_Support::Laws.Collector()

        let opened = try await accounts.open(owner: owner, allowance: 3)
        laws.expect("the token of an opened account finds it", try await admission.holder(token: opened.token).owner, owner)
        laws.expect("an opened account has the allowance it was opened with", try await admission.account(owner: owner).allowance, 3)

        _ = try await accounts.limit(owner: owner, allowance: nil)
        laws.expect("an allowance that was taken away is gone", try await admission.account(owner: owner).allowance, nil)

        let renewed = try await accounts.renew(owner: owner)
        laws.expect("the renewed token finds the account", try await admission.holder(token: renewed.token).owner, owner)
        laws.expect(
            "the token before a renewal finds no account",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await admission.holder(token: opened.token) },
            "notFound"
        )

        _ = try await accounts.close(owner: owner)
        laws.expect(
            "a closed account is not found",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await admission.account(owner: owner) },
            "notFound"
        )
        return laws.violations
    }

    public static func violations(
        of dispatch: Delivery.Dispatch,
        messages: Delivery.Messages,
        to destination: Delivery.Destination
    ) async throws(Delivery.Refusal) -> [SQL_Test_Support::Laws.Violation] {
        let laws = SQL_Test_Support::Laws.Collector()

        let published = try await messages.publish(draft: .init(destination: destination, limit: 1))
        let attempts = try await dispatch.pass(limit: 100).filter { $0.message == published.id }
        laws.expect("a pass makes one attempt for a due message", attempts.map(\.number), [1])
        laws.expect("the attempt a pass makes is kept with its message", try await messages.message(id: published.id).attempts, attempts)
        laws.expect("a message with no attempt left is not attempted again", try await dispatch.pass(limit: 100).contains { $0.message == published.id }, false)
        return laws.violations
    }

    public static func violations(
        of base: Delivery.Dispatch.Base,
        messages: Delivery.Messages,
        to destination: Delivery.Destination
    ) async throws(Delivery.Refusal) -> [SQL_Test_Support::Laws.Violation] {
        try await violations(of: Delivery.Dispatch(over: base), messages: messages, to: destination)
    }
}
