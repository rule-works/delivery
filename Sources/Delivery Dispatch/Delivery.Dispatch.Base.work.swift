import Cardinal
public import Clock_Concurrency
public import Delivery

extension Delivery.Dispatch.Base {
    static func work(over base: Self, every interval: Swift.Duration, on clock: some Clock.`Protocol`<Swift.Duration>) async {
        await withTaskGroup(of: Delivery.Destination.Origin?.self) { group in
            var flights = Delivery.Dispatch.Flights()
            var due = true
            var resting = false
            while !Task.isCancelled {
                let room = Swift.min(batch, slots.subtract.saturating(flights.count))
                if due, room > 0 {
                    let deadline = clock.now.advanced(by: span)
                    let leased = await lease(over: base, limit: room, excluding: Delivery.Dispatch.Flights.full(flights))
                    for message in leased {
                        let origin = message.message.destination.origin
                        Delivery.Dispatch.Flights.start(&flights, to: origin)
                        group.addTask {
                            do throws(Delivery.Refusal) { _ = try await attempt(message, over: base, by: deadline, on: clock) } catch {}
                            return origin
                        }
                    }
                    due = Cardinal(Swift.UInt(leased.count)) >= room
                    continue
                }
                if !due, !resting {
                    resting = true
                    group.addTask {
                        do { try await clock.sleep(for: interval) } catch {}
                        return nil
                    }
                }
                guard let ended = await group.next() else { return }
                if let origin = ended {
                    if Delivery.Dispatch.Flights.end(&flights, to: origin) { due = true }
                } else {
                    resting = false
                    due = true
                }
            }
        }
    }

    static let slots: Cardinal = 64

    static let batch: Cardinal = 4

    private static func lease(
        over base: Self,
        limit: Cardinal,
        excluding origins: [Delivery.Destination.Origin]
    ) async -> [Delivery.Message.Leased] {
        do throws(Delivery.Refusal) { return try await base.queue.lease(limit: limit, excluding: origins) } catch { return [] }
    }
}

extension Delivery.Dispatch.Base {
    public func work(every interval: Swift.Duration, on clock: some Clock.`Protocol`<Swift.Duration>) async {
        await Self.work(over: self, every: interval, on: clock)
    }
}
