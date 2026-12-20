import Byte
import Delivery
import Delivery_SQL
import ISO_9075_Call_Level_Interface
import NIST_FIPS_180_4
import SQL
import Time

extension Delivery {
    enum Ledger {}
}

extension Delivery.Ledger {
    static let day = 86_400

    static let hold = 60

    static func digest(of token: Swift.String) -> Swift.String {
        NIST.FIPS.`180`.`4`.SHA256.digest(token.utf8.map(Byte.init(bitPattern:))).hex
    }

    static func seconds(_ moment: Time.Instant) -> Swift.Int { Swift.Int(moment.seconds) }
}

extension Delivery.Ledger {
    static func detail(
        of id: Delivery.Message.ID,
        owner: Delivery.Owner,
        _ connection: borrowing some ISO.`9075`.Connection & ~Copyable & ~Escapable
    ) throws(ISO.`9075`.Error) -> Delivery.Message.Detail? {
        let message = Delivery.Message.Record.all.of(id).of(owner)
        guard let record = try message.fetch.one(connection) else { return nil }
        let attempts = try Delivery.Attempt.Record.all.of(message.select { $0.id }).order { $0.number }.limit(record.attempts).fetch.all(connection)
        return Delivery.Message.Detail(message: .init(record), attempts: attempts.map(Delivery.Attempt.init))
    }
}
