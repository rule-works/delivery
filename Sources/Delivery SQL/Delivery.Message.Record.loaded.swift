package import Delivery
package import SQL

extension Delivery.Message.Record {
    package static var loaded: some SQL.Loading<Self, Delivery.Message.Detail> {
        SQL.Loaded(
            Delivery.Message.Detail.init(_:attempts:) as (Self, [Delivery.Attempt.Record]) -> Delivery.Message.Detail,
            SQL.Own(\.self),
            SQL.Related(Delivery.Attempt.Record.all.order { ($0.message, $0.number) }, by: { $0.message }, of: { $0.id })
        )
    }
}
