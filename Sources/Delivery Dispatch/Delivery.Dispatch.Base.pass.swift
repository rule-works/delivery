import Cardinal
import Clock_Concurrency
import Delivery

extension Delivery.Dispatch.Base {
    static func pass(over base: Self, limit: Cardinal, on clock: some Clock.`Protocol`<Swift.Duration>) async throws(Delivery.Refusal) -> [Delivery.Attempt] {
        let deadline = clock.now.advanced(by: span)
        let leased = try await base.queue.lease(limit: limit, excluding: [])
        let results = await withTaskGroup(of: Placed.self) { group in
            for (place, message) in leased.enumerated() {
                group.addTask {
                    do throws(Delivery.Refusal) {
                        return Placed(place: place, result: .success(try await attempt(message, over: base, by: deadline, on: clock)))
                    } catch {
                        return Placed(place: place, result: .failure(error))
                    }
                }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        return try results.sorted { $0.place < $1.place }.map { placed throws(Delivery.Refusal) in try placed.result.get() }
    }
}
