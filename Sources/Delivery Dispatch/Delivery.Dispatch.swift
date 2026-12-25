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
                return Program<Delivery.Attempt>.traverse(try leased(), attempt)
            } catch {
                return .failed(error)
            }
        }
    }

    static func attempt(of leased: Delivery.Message.Leased) -> Program<Delivery.Attempt> {
        .call(sender, Delivery.Sender.Send.self, .init(leased: leased)) { outcome in
            .call(
                queue,
                Delivery.Queue.Record.self,
                .init(message: leased.message.id, number: leased.number, outcome: outcome())
            )
        }
    }

    static var queue: Interface::Interface.Path<Base, Delivery.Queue> {
        Interface::Interface.Path<Base, Base>.root.appending(Base.Structure.queue.self)
    }

    static var sender: Interface::Interface.Path<Base, Delivery.Sender> {
        Interface::Interface.Path<Base, Base>.root.appending(Base.Structure.sender.self)
    }
}
