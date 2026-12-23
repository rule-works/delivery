public import Delivery
public import ISO_9075_Call_Level_Interface
public import SQL
public import SQL_Interface

extension Delivery.Admission: SQL.Interface {
    public init(_ database: some ISO.`9075`.Database) {
        self.init(over: database)
    }
}
