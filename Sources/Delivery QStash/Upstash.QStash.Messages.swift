import Byte
import Cardinal
public import Delivery
import HTTP
import IETF_RFC_9110
import Interface
public import Operation
public import Time
public import Upstash
public import Upstash_QStash

extension Upstash.QStash.Messages {
    public typealias Program<Output> = Operation.Program<Delivery.Messages.Call, Output, Upstash.QStash.Failure>

    public init(over messages: Delivery.Messages, now: @escaping @Sendable () -> Time.Instant) {
        self.init(
            publish: { input throws(Upstash.QStash.Failure) in try await Self.publish(input, now: now).run(on: messages) },
            get: { input throws(Upstash.QStash.Failure) in try await Self.get(input).run(on: messages) },
            cancel: { input throws(Upstash.QStash.Failure) in try await Self.cancel(input).run(on: messages) }
        )
    }
}

extension Upstash.QStash.Messages {
    public static func publish(_ input: Publish.Input, now: () -> Time.Instant) -> Program<Upstash.QStash.Published> {
        let draft: Delivery.Message.Draft
        do throws(Upstash.QStash.Failure) {
            draft = try Self.draft(of: input, now: now)
        } catch {
            return .failed(error)
        }
        return .call(.root, Delivery.Messages.Publish.self, .init(draft: draft)) { message in
            do throws(Delivery.Refusal) {
                return .done(Upstash.QStash.Published(messageId: .init(rawValue: try message().id.text)))
            } catch {
                return .failed(Upstash.QStash.Failure(error))
            }
        }
    }

    public static func get(_ input: Get.Input) -> Program<Upstash.QStash.Message> {
        .call(.root, Delivery.Messages.Message.self, .init(id: .init(input.id.description))) { detail in
            do throws(Delivery.Refusal) {
                let detail = try detail()
                guard case .waiting = detail.standing else { return .failed(Upstash.QStash.Failure(.notFound)) }
                return .done(Upstash.QStash.Message(detail.message))
            } catch {
                return .failed(Upstash.QStash.Failure(error))
            }
        }
    }

    public static func cancel(_ input: Cancel.Input) -> Program<Upstash.QStash.Cancelled> {
        .call(.root, Delivery.Messages.Cancel.self, .init(id: .init(input.id.description))) { detail in
            do throws(Delivery.Refusal) {
                _ = try detail()
                return .done(Upstash.QStash.Cancelled())
            } catch {
                return .failed(Upstash.QStash.Failure(error))
            }
        }
    }
}

extension Upstash.QStash.Messages {
    static func draft(of input: Publish.Input, now: () -> Time.Instant) throws(Upstash.QStash.Failure) -> Delivery.Message.Draft {
        if let name = Upstash.QStash.Unserved.first(in: input.options) {
            throw .refused(Upstash.QStash.Error(error: "\(name) is not served"), .badRequest)
        }
        guard (input.retries?.count ?? 0) <= Upstash.QStash.Unserved.retries else {
            throw .refused(Upstash.QStash.Error(error: "\(Upstash.QStash.Header.retries) is over \(Upstash.QStash.Unserved.retries)"), .badRequest)
        }
        guard input.delay.map({ Swift.Int(clamping: $0.seconds) }) ?? 0 <= Upstash.QStash.Unserved.delay else {
            throw .refused(Upstash.QStash.Error(error: "\(Upstash.QStash.Header.delay) is over \(Upstash.QStash.Unserved.delay) seconds"), .badRequest)
        }
        guard (input.notBefore?.seconds ?? 0) <= Upstash.QStash.Unserved.moment else {
            throw .refused(Upstash.QStash.Error(error: "\(Upstash.QStash.Header.notBefore) is over \(Upstash.QStash.Unserved.moment)"), .badRequest)
        }
        let method = input.method ?? .post
        guard Upstash.QStash.Unserved.served.contains(method) else {
            throw .refused(Upstash.QStash.Error(error: "the method \(method.rawValue) is not served"), .badRequest)
        }
        let destination: Delivery.Destination
        do throws(Delivery.Destination.Refusal) {
            destination = try Delivery.Destination(input.destination.description)
        } catch {
            throw .refused(Upstash.QStash.Error(error: "the destination is not a public http or https address"), .badRequest)
        }
        let type = input.type.map { [HTTP.Field(name: .contentType, value: .init(unchecked: $0.description))] } ?? []
        let due =
            input.notBefore.map { Time.Instant(secondsSinceUnixEpoch: Swift.Int64($0.seconds)) }
            ?? input.delay.map { now() + .seconds(Swift.Int(clamping: $0.seconds)) }
        return Delivery.Message.Draft(
            destination: destination,
            method: method,
            headers: .init(type + input.forward),
            body: input.body,
            due: due,
            limit: Cardinal(Swift.UInt(clamping: (input.retries?.count ?? 3) + 1))
        )
    }
}
