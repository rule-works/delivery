public import Cardinal
public import Delivery
import Interface
public import Operation

extension Delivery.Dispatch {
    public typealias Program<Output> = Operation.Program<Base.Call, Output, Delivery.Refusal>

    public init(queue: Delivery.Queue, sender: Delivery.Sender) {
        self.init(over: Base(queue: queue, sender: sender))
    }

    public init(over base: Base) {
        self.init(pass: { input throws(Delivery.Refusal) in try await Self.program(limit: input.limit).run(on: base) })
    }
}

extension Delivery.Dispatch {
    public static func program(limit: Cardinal) -> Program<[Delivery.Attempt]> {
        .call(queue, Delivery.Queue.Lease.self, .init(limit: limit)) { leased in
            do throws(Delivery.Refusal) {
                return attempts(of: ArraySlice(try leased()), after: [])
            } catch {
                return .failed(error)
            }
        }
    }

    static func attempts(of leased: ArraySlice<Delivery.Message.Leased>, after done: [Delivery.Attempt]) -> Program<[Delivery.Attempt]> {
        guard let first = leased.first else { return .done(done) }
        return .call(sender, Delivery.Sender.Send.self, .init(leased: first)) { outcome in
            Program<Delivery.Attempt>.call(
                queue,
                Delivery.Queue.Record.self,
                .init(message: first.message.id, number: first.number, outcome: outcome())
            )
            .flatMap { attempts(of: leased.dropFirst(), after: done + [$0]) }
        }
    }

    static var queue: Interface::Interface.Path<Base, Delivery.Queue> {
        Interface::Interface.Path<Base, Base>.root.appending(Base.Structure.queue.self)
    }

    static var sender: Interface::Interface.Path<Base, Delivery.Sender> {
        Interface::Interface.Path<Base, Base>.root.appending(Base.Structure.sender.self)
    }
}
