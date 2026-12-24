public import Delivery
public import ISO_9075_3
public import SQL
public import SQL_Interface

extension Delivery.Admission: SQL.Interface {
    public init(_ database: some ISO.`9075`.`3`.Database) {
        self.init(over: database)
    }
}
