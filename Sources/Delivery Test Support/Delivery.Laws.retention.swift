public import Delivery
public import Delivery_Store
public import SQL_Test_Support
import Time_Test_Support

extension Delivery.Laws {
    public static func retention<Database>(
        of store: Delivery.Store<Database>
    ) async throws(Delivery.Refusal) -> [SQL_Test_Support::Laws.Violation] {
        let laws = SQL_Test_Support::Laws.Collector()
        let database = store.database
        guard await laws.attempt("the schema installs", { try await Delivery.Store.install(store) }) != nil else { return laws.violations }
        guard let destination = await laws.attempt("a public https address is a destination", { () throws(Delivery.Destination.Refusal) in try Delivery.Destination("https://example.com/kept") })
        else {
            return laws.violations
        }
        let length: Swift.Int64 = 86_400
        let start = length * 40_000
        let due = start + 30 * length
        let (owner, other) = (Delivery.Owner("kept_owner"), Delivery.Owner("kept_other"))
        func messages(_ seconds: Swift.Int64, _ owner: Delivery.Owner, name: Swift.String = "") -> Delivery.Messages {
            Delivery.Messages(database, owner: owner, now: { SQL_Test_Support::Laws.instant(seconds) }, name: { .init(name) })
        }
        func queue(_ seconds: Swift.Int64) -> Delivery.Queue { Delivery.Queue(database, now: { SQL_Test_Support::Laws.instant(seconds) }) }
        func accounts(_ token: Swift.String) -> Delivery.Accounts {
            Delivery.Accounts(database, now: { SQL_Test_Support::Laws.instant(start) }, secret: { .init(token) })
        }
        func used(_ owner: Delivery.Owner) async throws(Delivery.Refusal) -> Delivery.Usage {
            try await accounts("kept_unused").usage(owner: owner, from: SQL_Test_Support::Laws.instant(start), to: SQL_Test_Support::Laws.instant(start + length))
        }
        func standing(_ seconds: Swift.Int64, _ owner: Delivery.Owner, _ name: Swift.String) async -> Swift.String {
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(seconds, owner).message(id: .init(name)) }
        }
        _ = try await queue(start).purge(limit: 1000)
        let token = try await accounts("kept_token").open(owner: owner, allowance: nil).token
        _ = try await accounts("kept_other_token").open(owner: other, allowance: nil)

        for (name, limit) in [("kept_delivered", 1), ("kept_failed", 1), ("kept_cancelled", 1), ("kept_waiting", 3)] as [(Swift.String, Cardinal)] {
            _ = try await messages(start, owner, name: name).publish(draft: .init(destination: destination, limit: limit))
        }
        _ = try await queue(start).record(message: .init("kept_delivered"), number: 1, outcome: .answered(status: 200))
        _ = try await queue(start).record(message: .init("kept_failed"), number: 1, outcome: .unreachable)
        _ = try await queue(start).record(message: .init("kept_waiting"), number: 1, outcome: .unreachable)
        _ = try await messages(start, owner).cancel(id: .init("kept_cancelled"))
        _ = try await messages(start, other, name: "kept_theirs").publish(draft: .init(destination: destination, limit: 1))
        _ = try await queue(start + length).record(message: .init("kept_theirs"), number: 1, outcome: .unreachable)
        let before = try await used(owner)
        laws.expect("three attempts were made", before, .init(attempts: 3))

        laws.expect("a message is kept until the retention time is over", try await queue(due - 1).purge(limit: 100), 0)
        laws.expect("a round deletes no more than its limit", try await queue(due).purge(limit: 2), 2)
        laws.expect("the next round deletes the rest", try await queue(due).purge(limit: 100), 1)
        for name in ["kept_delivered", "kept_failed", "kept_cancelled"] {
            laws.expect("a message is deleted when the retention time is over", await standing(due, owner, name), "notFound")
        }
        laws.expect("a message that still waits is kept", await standing(due, owner, "kept_waiting"), "no refusal")
        laws.expect("the time runs from the failure, not from the publish", await standing(due, other, "kept_theirs"), "no refusal")
        laws.expect("deleting messages changes no usage", try await used(owner), before)

        let theirs = try await used(other)
        laws.expect("a closed account says how many messages went", try await accounts("kept_unused").close(owner: owner), .init(messages: 1))
        laws.expect("a closed account keeps no message", await standing(due, owner, "kept_waiting"), "notFound")
        laws.expect("a closed account keeps its usage", try await used(owner), before)
        laws.expect("closing one account leaves another's message", await standing(due, other, "kept_theirs"), "no refusal")
        laws.expect("closing one account leaves another's usage", try await used(other), theirs)
        laws.expect(
            "a closed account is held by no token",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await Delivery.Admission(database).holder(token: token) },
            "notFound"
        )
        laws.expect(
            "an account is closed once",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await accounts("kept_unused").close(owner: owner) },
            "notFound"
        )
        return laws.violations
    }
}
