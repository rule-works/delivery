public import Clock_Concurrency
public import Delivery

extension Delivery.Dispatch {
    public init(queue: Delivery.Queue, sender: Delivery.Sender, on clock: some Clock.`Protocol`<Swift.Duration> = Swift.ContinuousClock()) {
        self.init(over: Base(queue: queue, sender: sender), on: clock)
    }

    public init(over base: Base, on clock: some Clock.`Protocol`<Swift.Duration> = Swift.ContinuousClock()) {
        self.init(pass: { input throws(Delivery.Refusal) in try await Base.pass(over: base, limit: input.limit, on: clock) })
    }
}
