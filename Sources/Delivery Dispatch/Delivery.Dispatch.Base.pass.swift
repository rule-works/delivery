import Cardinal
import Clock_Concurrency
import Delivery

extension Delivery.Dispatch.Base {
    static func pass(over base: Self, limit: Cardinal, on clock: some Clock.`Protocol`<Swift.Duration>) async throws(Delivery.Refusal) -> [Delivery.Attempt] {
        let deadline = clock.now.advanced(by: span)
        let leased = try await base.queue.lease(limit: limit, excluding: [])
        let results = await withTaskGroup(of: (Swift.Int, Swift.Result<Delivery.Attempt, Delivery.Refusal>).self) { group in
            for (place, message) in leased.enumerated() {
                group.addTask {
                    do throws(Delivery.Refusal) {
                        return (place, .success(try await attempt(message, over: base, by: deadline, on: clock)))
                    } catch {
                        return (place, .failure(error))
                    }
                }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        return try results.sorted { $0.0 < $1.0 }.map { _, result throws(Delivery.Refusal) in try result.get() }
    }
}
