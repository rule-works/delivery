import Clock_Concurrency
import Delivery

extension Delivery.Dispatch.Base {
    static func attempt<Timer: Clock.`Protocol`<Swift.Duration>>(
        _ leased: Delivery.Message.Leased,
        over base: Self,
        by deadline: Timer.Instant,
        on clock: Timer
    ) async throws(Delivery.Refusal) -> Delivery.Attempt {
        guard clock.now < deadline else { throw .unavailable }
        let outcome: Delivery.Attempt.Outcome
        do throws(Clock.Interruption<Never>) {
            outcome = try await clock.within(.at(deadline)) { await base.sender.send(leased: leased) }
        } catch {
            outcome = .unreachable
        }
        if outcome == .unreachable, Task.isCancelled { throw .unavailable }
        return try await base.queue.record(message: leased.message.id, number: leased.number, outcome: outcome)
    }

    static var span: Swift.Duration { Delivery.Queue.hold * 3 / 4 }
}
