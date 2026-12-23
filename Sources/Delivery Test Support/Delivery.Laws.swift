import Byte_Test_Support
public import Delivery
import Delivery_Dispatch
public import Delivery_Store
public import SQL_Test_Support
import Synchronization
import Time_Test_Support

extension Delivery {
    public enum Laws {}
}

extension Delivery.Laws {
    public static func violations<Database>(
        of store: Delivery.Store<Database>
    ) async throws(Delivery.Refusal) -> [SQL_Test_Support::Laws.Violation] {
        let laws = SQL_Test_Support::Laws.Collector()
        let database = store.database
        guard await laws.attempt("the schema installs", { try await Delivery.Store.install(store) }) != nil else { return laws.violations }
        let backoff: Throttle.Backoff
        do throws(Throttle.Error) {
            backoff = try Throttle.Backoff(first: .seconds(10), ceiling: .seconds(25))
        } catch {
            laws.record("a wait of ten seconds is a backoff", expected: "no error", actual: "\(error)")
            return laws.violations
        }
        func messages(_ seconds: Swift.Int64, _ owner: Swift.String = "a", name: Swift.String = "") -> Delivery.Messages {
            Delivery.Messages(database, owner: .init(owner), now: { SQL_Test_Support::Laws.instant(seconds) }, name: { .init(name) })
        }
        func queue(_ seconds: Swift.Int64) -> Delivery.Queue { Delivery.Queue(database, backoff: backoff, now: { SQL_Test_Support::Laws.instant(seconds) }) }
        let destination: Delivery.Destination
        do throws(Delivery.Destination.Refusal) {
            destination = try Delivery.Destination("https://example.com/hook")
        } catch {
            laws.record("a public https address is a destination", expected: "no error", actual: "\(error)")
            return laws.violations
        }
        let headers: IETF.RFC.`9110`.Message.Headers = [
            IETF.RFC.`9110`.Field(name: .contentType, value: .init(unchecked: "application/json")),
            IETF.RFC.`9110`.Field(name: .init(unchecked: "X-Note"), value: .init(unchecked: "a: b")),
        ]
        let body: [Byte] = [Swift.UInt8]([0x7B, 0x7D, 0x00, 0xFF]).map { Byte(bitPattern: $0) }

        laws.expect("an owner with no messages has none that failed", try await messages(100).failed(limit: 10, after: nil), [])
        laws.expect("an empty queue leases nothing", try await queue(100).lease(limit: 10), [])

        let first = try await messages(100, name: "m1").publish(draft: .init(destination: destination, headers: headers, body: body, limit: 3))
        laws.expect(
            "a message is kept as it was accepted, due at once",
            first,
            .init(
                id: .init("m1"),
                destination: destination,
                method: .post,
                headers: headers,
                body: body,
                due: SQL_Test_Support::Laws.instant(100),
                limit: 3,
                accepted: SQL_Test_Support::Laws.instant(100),
                cancelled: nil
            )
        )
        laws.expect("a message reads back as it was accepted", try await messages(101).message(id: first.id).message, first)
        laws.expect("a message with no attempt waits from its due moment", try await messages(101).message(id: first.id).standing, .waiting(due: SQL_Test_Support::Laws.instant(100)))
        laws.expect(
            "another owner does not find the message",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(101, "b").message(id: first.id) },
            "notFound"
        )
        laws.expect(
            "another owner cannot cancel the message",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(101, "b").cancel(id: first.id) },
            "notFound"
        )
        laws.expect(
            "a message with no attempt allowed is refused",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(101, name: "m0").publish(draft: .init(destination: destination, limit: 0)) },
            #"unreadable("a message has at least one attempt")"#
        )
        laws.expect("a refused message is not kept", await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(101).message(id: .init("m0")) }, "notFound")

        let later = try await messages(102, name: "m2").publish(draft: .init(destination: destination, due: SQL_Test_Support::Laws.instant(500), limit: 1))
        laws.expect("a message with a later moment is due then", later.due, SQL_Test_Support::Laws.instant(500))
        laws.expect("a message that is not due is not leased", try await queue(110).lease(limit: 10).map(\.message.id), [first.id])
        laws.expect("a leased message is not leased again while it is held", try await queue(120).lease(limit: 10), [])
        laws.expect("a hold ends by itself, and the attempt keeps its number", try await queue(170).lease(limit: 10), [.init(message: first, owner: .init("a"), number: 1)])

        laws.expect(
            "an attempt that is not the next one is refused",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await queue(171).record(message: first.id, number: 2, outcome: .unreachable) },
            #"unreadable("attempt 2 is not the next attempt of this message")"#
        )
        laws.expect("a refused attempt is not kept", try await messages(171).message(id: first.id).attempts, [])
        laws.expect(
            "an attempt of a message that is not kept is not found",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await queue(171).record(message: .init("none"), number: 1, outcome: .unreachable) },
            "notFound"
        )

        let one = try await queue(180).record(message: first.id, number: 1, outcome: .unreachable)
        laws.expect(
            "an attempt that failed sets the next moment by the backoff",
            one,
            .init(message: first.id, number: 1, at: SQL_Test_Support::Laws.instant(180), outcome: .unreachable, next: SQL_Test_Support::Laws.instant(190))
        )
        laws.expect("a message whose attempt failed waits until the next moment", try await messages(181).message(id: first.id).standing, .waiting(due: SQL_Test_Support::Laws.instant(190)))
        laws.expect("a recorded attempt lets the message go, but not before its next moment", try await queue(189).lease(limit: 10), [])
        laws.expect("a message is leased again from its next moment, for the next attempt", try await queue(190).lease(limit: 10), [.init(message: first, owner: .init("a"), number: 2)])
        let two = try await queue(191).record(message: first.id, number: 2, outcome: .answered(status: 503))
        laws.expect("the next moment follows the wait after the attempt's number", two.next, SQL_Test_Support::Laws.instant(211))
        laws.expect("no message is leased beyond the limit asked", try await queue(600).lease(limit: 1).map(\.message.id), [first.id])
        let three = try await queue(601).record(message: first.id, number: 3, outcome: .answered(status: 500))
        laws.expect("the last attempt allowed sets no next moment", three.next, nil)
        laws.expect("a message whose last attempt failed has failed", try await messages(602).message(id: first.id).standing, .failed(at: SQL_Test_Support::Laws.instant(601)))
        laws.expect("a failed message is listed with its attempts, oldest first", try await messages(602).failed(limit: 10, after: nil).map(\.attempts), [[one, two, three]])
        laws.expect("another owner's failed messages are not listed", try await messages(602, "b").failed(limit: 10, after: nil), [])
        laws.expect("a failed message is not leased", try await queue(700).lease(limit: 10).map(\.message.id), [later.id])
        laws.expect("a failed list holds no more than the limit asked", try await messages(602).failed(limit: 0, after: nil), [])
        laws.expect("a failed list starts after the message asked", try await messages(602).failed(limit: 10, after: first.id), [])
        laws.expect("a failed message cannot be cancelled", await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(700).cancel(id: first.id) }, "settled")
        laws.expect(
            "an attempt after the last one is refused",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await queue(700).record(message: first.id, number: 4, outcome: .unreachable) },
            #"unreadable("attempt 4 is not the next attempt of this message")"#
        )

        let done = try await queue(701).record(message: later.id, number: 1, outcome: .answered(status: 204))
        laws.expect("a success sets no next moment", done.next, nil)
        laws.expect("a message that met success is delivered", try await messages(702).message(id: later.id).standing, .delivered(at: SQL_Test_Support::Laws.instant(701)))
        laws.expect("a delivered message has not failed", try await messages(702).failed(limit: 10, after: nil).map(\.message.id), [first.id])
        laws.expect(
            "a delivered message cannot be sent again",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(702, name: "m9").resend(id: later.id) },
            "settled"
        )

        let copy = try await messages(800, name: "m3").resend(id: first.id)
        laws.expect(
            "a failed message is sent again as a copy, due at once",
            copy,
            .init(
                id: .init("m3"),
                destination: destination,
                method: .post,
                headers: headers,
                body: body,
                due: SQL_Test_Support::Laws.instant(800),
                limit: 3,
                accepted: SQL_Test_Support::Laws.instant(800),
                cancelled: nil
            )
        )
        laws.expect(
            "a name that a message has is not given twice",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(801, "b", name: "m3").publish(draft: .init(destination: destination)) },
            "unavailable"
        )
        let cancelled = try await messages(810).cancel(id: copy.id)
        laws.expect("a cancelled message stands as cancelled", cancelled.standing, .cancelled(at: SQL_Test_Support::Laws.instant(810)))
        laws.expect("a cancelled message is not leased", try await queue(900).lease(limit: 10), [])
        laws.expect(
            "a cancelled message cannot be cancelled again",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(900).cancel(id: copy.id) },
            "settled"
        )

        let ended = try await messages(910, name: "m6").publish(draft: .init(destination: destination, limit: 1))
        _ = try await queue(910).lease(limit: 10)
        _ = try await messages(911).cancel(id: ended.id)
        _ = try await queue(912).record(message: ended.id, number: 1, outcome: .unreachable)
        laws.expect(
            "a message cancelled while its last attempt was under way stands as cancelled",
            try await messages(913).message(id: ended.id).standing,
            .cancelled(at: SQL_Test_Support::Laws.instant(911))
        )
        laws.expect("a cancelled message is not listed as failed", try await messages(913).failed(limit: 10, after: nil).map(\.message.id), [first.id])
        laws.expect(
            "a cancelled message cannot be sent again",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(913, name: "m9").resend(id: ended.id) },
            "settled"
        )

        laws.expect(
            "a message that is not kept cannot be sent again",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(914, name: "m9").resend(id: .init("none")) },
            "notFound"
        )

        let fourth = try await messages(1000, name: "m4").publish(draft: .init(destination: destination, method: .put, limit: 2))
        let fifth = try await messages(1001, name: "m5").publish(draft: .init(destination: destination, limit: 2))
        let sender = Delivery.Sender(send: { input in input.leased.message.id == fourth.id ? .answered(status: 200) : .unreachable })
        let passed = try await Delivery.Dispatch(queue: queue(1010), sender: sender).pass(limit: 10)
        laws.expect(
            "a pass makes one attempt for each due message, the one due first first, and keeps what the sender met",
            passed,
            [
                .init(message: fourth.id, number: 1, at: SQL_Test_Support::Laws.instant(1010), outcome: .answered(status: 200), next: nil),
                .init(message: fifth.id, number: 1, at: SQL_Test_Support::Laws.instant(1010), outcome: .unreachable, next: SQL_Test_Support::Laws.instant(1020)),
            ]
        )
        laws.expect("a pass with nothing due makes no attempt", try await Delivery.Dispatch(queue: queue(1011), sender: sender).pass(limit: 10), [])

        for (name, at) in [("c1", 1100), ("c2", 1101), ("c3", 1101)] as [(Swift.String, Swift.Int64)] {
            let message = try await messages(at, "c", name: name).publish(draft: .init(destination: destination, limit: 1))
            _ = try await queue(at).record(message: message.id, number: 1, outcome: .unreachable)
        }
        laws.expect("a failed list is newest first, by id where the moments are equal", try await messages(1102, "c").failed(limit: 2, after: nil).map(\.message.id), [.init("c3"), .init("c2")])
        laws.expect(
            "the next page of a failed list starts after the last message of the one before",
            try await messages(1102, "c").failed(limit: 2, after: .init("c2")).map(\.message.id),
            [.init("c1")]
        )
        laws.expect("a message with the same moment as the last one is on the next page", try await messages(1102, "c").failed(limit: 1, after: .init("c3")).map(\.message.id), [.init("c2")])
        laws.expect(
            "a failed list does not start after another owner's message",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(1102, "c").failed(limit: 10, after: first.id) },
            "notFound"
        )
        return laws.violations + (try await accounts(of: store)) + (try await leases(of: store))
    }
}

extension Delivery.Laws {
    public static func accounts<Database>(
        of store: Delivery.Store<Database>
    ) async throws(Delivery.Refusal) -> [SQL_Test_Support::Laws.Violation] {
        let laws = SQL_Test_Support::Laws.Collector()
        let database = store.database
        let length = Swift.Int64(Time.Conversion.Seconds.day)
        let day = length * 30_000
        let made = Atomic(0)
        func accounts(_ seconds: Swift.Int64) -> Delivery.Accounts {
            Delivery.Accounts(
                database,
                now: { SQL_Test_Support::Laws.instant(seconds) },
                secret: { .init("law_\(made.add(1, ordering: .relaxed).newValue)") }
            )
        }
        func messages(_ seconds: Swift.Int64, _ owner: Delivery.Owner, name: Swift.String) -> Delivery.Messages {
            Delivery.Messages(database, owner: owner, now: { SQL_Test_Support::Laws.instant(seconds) }, name: { .init(name) })
        }
        let admission = Delivery.Admission(database)
        let (first, second, nobody) = (Delivery.Owner("law_first"), Delivery.Owner("law_second"), Delivery.Owner("law_nobody"))
        let destination: Delivery.Destination
        do throws(Delivery.Destination.Refusal) {
            destination = try Delivery.Destination("https://example.com/hook")
        } catch {
            laws.record("a public https address is a destination", expected: "no error", actual: "\(error)")
            return laws.violations
        }

        let opened = try await accounts(day).open(owner: first, allowance: 1)
        let signing = Delivery.Account.Signing(current: .init("law_2"), next: .init("law_3"))
        laws.expect("an opened account gets the token and the signing secrets that were made, in that order", opened == .init(token: .init("law_1"), signing: signing), true)
        laws.expect("the account that holds a token is found by it", try await admission.holder(token: opened.token) == .init(owner: first, signing: signing, allowance: 1), true)
        laws.expect("an account is found by its owner", try await admission.account(owner: first) == .init(owner: first, signing: signing, allowance: 1), true)
        laws.expect(
            "a token that no account holds finds none",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await admission.holder(token: .init("law_none")) },
            "notFound"
        )
        laws.expect(
            "a signing secret is no token",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await admission.holder(token: .init(signing.current.text)) },
            "notFound"
        )
        laws.expect("an owner without an account has none", await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await admission.account(owner: nobody) }, "notFound")
        laws.expect(
            "an owner has one account",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await accounts(day).open(owner: first, allowance: nil) },
            #"unreadable("the account exists")"#
        )
        laws.expect("a refused opening changes nothing", try await admission.holder(token: opened.token).allowance == 1, true)
        _ = try await accounts(day).open(owner: second, allowance: nil)
        laws.expect("an account without an allowance has none", try await admission.account(owner: second).allowance == nil, true)

        laws.expect("an allowance can be set to none and back", try await accounts(day).limit(owner: first, allowance: nil) == .init(allowance: nil), true)
        laws.expect("an account whose allowance was taken away has none", try await admission.account(owner: first).allowance == nil, true)
        laws.expect("a new allowance is the account's allowance", try await accounts(day).limit(owner: first, allowance: 1) == .init(allowance: 1), true)
        laws.expect("the allowance set is the one kept", try await admission.account(owner: first).allowance == 1, true)
        laws.expect(
            "an owner without an account has no allowance to set",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await accounts(day).limit(owner: nobody, allowance: 1) },
            "notFound"
        )

        let tokenless = Delivery.Accounts(database, now: { SQL_Test_Support::Laws.instant(day) }, secret: { .init("") })
        laws.expect(
            "an account without a token is not opened",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await tokenless.open(owner: .init("law_tokenless"), allowance: nil) },
            #"unreadable("an account has an owner and a token")"#
        )
        laws.expect(
            "an account without an owner is not opened",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await accounts(day).open(owner: .init(""), allowance: nil) },
            #"unreadable("an account has an owner and a token")"#
        )
        laws.expect(
            "an account is not renewed without a token",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await tokenless.renew(owner: first) },
            #"unreadable("an account has an owner and a token")"#
        )

        let renewed = try await accounts(day + 1).renew(owner: first)
        laws.expect("a renewed account gets a new token and keeps its signing secrets", renewed.token != opened.token && renewed.signing == signing, true)
        laws.expect(
            "the token before a renewal holds no account",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await admission.holder(token: opened.token) },
            "notFound"
        )
        laws.expect("the renewed token holds the account", try await admission.holder(token: renewed.token).owner == first, true)
        laws.expect(
            "an owner without an account cannot renew",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await accounts(day + 1).renew(owner: nobody) },
            "notFound"
        )

        let span = (from: SQL_Test_Support::Laws.instant(day), to: SQL_Test_Support::Laws.instant(day + length))
        laws.expect("an account with no attempt has used nothing", try await accounts(day + 2).usage(owner: first, from: span.from, to: span.to) == .init(attempts: 0), true)
        let message = try await messages(day + 10, first, name: "law_m1").publish(draft: .init(destination: destination, limit: 1))
        let queue = Delivery.Queue(database, now: { SQL_Test_Support::Laws.instant(day + 20) })
        _ = try await queue.lease(limit: 100)
        _ = try await queue.record(message: message.id, number: 1, outcome: .unreachable)
        laws.expect("one attempt is one unit of usage, a failed one included", try await accounts(day + 30).usage(owner: first, from: span.from, to: span.to) == .init(attempts: 1), true)
        laws.expect(
            "usage is counted in its span only",
            try await accounts(day + 30).usage(owner: first, from: span.to, to: SQL_Test_Support::Laws.instant(day + 2 * length)) == .init(attempts: 0),
            true
        )
        laws.expect("another owner's attempts are not counted", try await accounts(day + 30).usage(owner: second, from: span.from, to: span.to) == .init(attempts: 0), true)
        laws.expect(
            "an account that used its allowance for the day cannot publish",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(day + 40, first, name: "law_m2").publish(draft: .init(destination: destination)) },
            "exhausted"
        )
        laws.expect(
            "an account that used its allowance for the day cannot send again",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(day + 40, first, name: "law_m4").resend(id: message.id) },
            "exhausted"
        )
        laws.expect(
            "a refused publish is not kept",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(day + 40, first, name: "").message(id: .init("law_m2")) },
            "notFound"
        )
        laws.expect(
            "the allowance is new on the next day",
            await SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await messages(day + length, first, name: "law_m3").publish(draft: .init(destination: destination)) },
            "no refusal"
        )

        let racing = Delivery.Owner("law_racing")
        _ = try await accounts(day).open(owner: racing, allowance: 1)
        let (left, right) = (messages(day + 50, racing, name: "law_r1"), messages(day + 50, racing, name: "law_r2"))
        async let one = SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await left.publish(draft: .init(destination: destination)) }
        async let two = SQL_Test_Support::Laws.refusal { () async throws(Delivery.Refusal) in _ = try await right.publish(draft: .init(destination: destination)) }
        let outcomes = await [one, two]
        laws.expect(
            "two publishes at the same moment do not both take the last place of an allowance",
            Swift.Set(outcomes),
            ["no refusal", "exhausted"]
        )
        return laws.violations
    }
}

extension Delivery.Laws {
    public static func leases<Database>(
        of store: Delivery.Store<Database>
    ) async throws(Delivery.Refusal) -> [SQL_Test_Support::Laws.Violation] {
        let laws = SQL_Test_Support::Laws.Collector()
        let database = store.database
        let owner = Delivery.Owner("law_lease")
        let start: Swift.Int64 = Swift.Int64(Time.Conversion.Seconds.day) * 40_000
        let (rounds, size) = (40, 16)
        let destination: Delivery.Destination
        do throws(Delivery.Destination.Refusal) {
            destination = try Delivery.Destination("https://example.com/hook")
        } catch {
            laws.record("a public https address is a destination", expected: "no error", actual: "\(error)")
            return laws.violations
        }
        func lease(_ queue: Delivery.Queue) async -> Swift.Result<[Delivery.Message.Leased], Delivery.Refusal> {
            do throws(Delivery.Refusal) {
                return .success(try await queue.lease(limit: 1_000))
            } catch {
                return .failure(error)
            }
        }
        var twice: Swift.Set<Swift.String> = []
        var missed: Swift.Set<Swift.String> = []
        for round in 0..<rounds {
            let seconds = start + Swift.Int64(round) * 1_000
            var published: Swift.Set<Swift.String> = []
            for index in 0..<size {
                let name = "law_lease_\(round)_\(index)"
                let messages = Delivery.Messages(database, owner: owner, now: { SQL_Test_Support::Laws.instant(seconds) }, name: { .init(name) })
                published.insert(try await messages.publish(draft: .init(destination: destination, limit: 1)).id.text)
            }
            let queue = Delivery.Queue(database, now: { SQL_Test_Support::Laws.instant(seconds) })
            async let first = lease(queue)
            async let second = lease(queue)
            let (one, two) = await (first, second)
            let ids = try one.get().map(\.message.id.text) + (try two.get().map(\.message.id.text))
            let ours = ids.filter(published.contains)
            twice.formUnion(Swift.Dictionary(grouping: ours) { $0 }.filter { $0.value.count > 1 }.keys)
            missed.formUnion(published.subtracting(ours))
            for id in Swift.Set(ours) {
                _ = try await queue.record(message: .init(id), number: 1, outcome: .answered(status: 200))
            }
        }
        laws.expect("two leases at once never take the same message", twice, [])
        laws.expect("two leases at once take every due message between them", missed, [])
        return laws.violations
    }
}
