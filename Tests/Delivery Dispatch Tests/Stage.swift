import Cardinal
import Clock_Concurrency
import Delivery
import Delivery_Dispatch
import Executor
import Synchronization
import Time

final class Stage: Sendable {
    struct Sent: Equatable {
        let message: String
        let process: String
        let second: Int64
    }

    struct Kept {
        let leased: Delivery.Message.Leased
        var free: Time.Instant
        var outcome: Delivery.Attempt.Outcome?
    }

    struct State {
        var kept: [Kept]
        var sent: [Sent] = []
    }

    let clock = Clock.Test()
    private let executor = Executor.Hosted(wake: {})
    // SAFETY: a Mutex, not an actor: it guards only short reads and writes from synchronous code, none across an await; no atomic holds a collection.
    private let state: Mutex<State>

    init(_ messages: [Delivery.Message.Leased]) {
        state = Mutex(State(kept: messages.map { Kept(leased: $0, free: $0.message.due) }))
    }
}

extension Stage {
    private var now: Time.Instant { clock.now.underlying }

    var sent: [Sent] { state.withLock { $0.sent } }

    func outcome(of message: String) -> Delivery.Attempt.Outcome? {
        state.withLock { state in state.kept.first { $0.leased.message.id.text == message }?.outcome }
    }

    var queue: Delivery.Queue {
        Delivery.Queue(
            lease: { [self] input in
                let now = now
                return state.withLock { state in
                    let due = state.kept.indices.filter { state.kept[$0].outcome == nil && state.kept[$0].free <= now && !input.origins.contains(state.kept[$0].leased.message.destination.origin) }
                    return due.prefix(Int(clamping: input.limit)).map { index in
                        state.kept[index].free = now.advanced(by: Delivery.Queue.hold)
                        return state.kept[index].leased
                    }
                }
            },
            record: { [self] input throws(Delivery.Refusal) in
                let recorded = state.withLock { state in
                    guard let index = state.kept.firstIndex(where: { $0.leased.message.id == input.message }), state.kept[index].outcome == nil else { return false }
                    state.kept[index].outcome = input.outcome
                    return true
                }
                guard recorded else { throw .unreadable("attempt \(input.number) is not the next attempt of this message") }
                return Delivery.Attempt(message: input.message, number: input.number, at: now, outcome: input.outcome, next: nil)
            },
            purge: { _ in 0 }
        )
    }

    func sender(_ process: String, taking time: @escaping @Sendable (Delivery.Message) -> Duration) -> Delivery.Sender {
        Delivery.Sender(send: { [self] input in
            let message = input.leased.message
            let sent = Sent(message: message.id.text, process: process, second: now.seconds)
            state.withLock { $0.sent.append(sent) }
            do { try await clock.sleep(for: time(message)) } catch { return .unreachable }
            return .answered(status: 200)
        })
    }
}

extension Stage {
    @discardableResult
    func start(_ work: @escaping @Sendable () async -> Void) -> Task<Void, Never> {
        let task = Task(executorPreference: executor) { await work() }
        executor.drain()
        return task
    }

    func advance(seconds: Int) {
        for _ in 0..<seconds {
            start { [clock] in await clock.advance(by: .seconds(1)) }
        }
    }
}
