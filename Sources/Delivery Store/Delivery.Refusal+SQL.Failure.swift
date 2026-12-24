public import Delivery
public import ISO_9075_3
public import SQL

extension Delivery.Refusal: SQL.Failure {
    public init(_ error: ISO.`9075`.`3`.Error) {
        self = .unavailable
    }
}
