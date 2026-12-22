public import Delivery
import Delivery_Schema
public import Delivery_Store
import SQL
import SQL_Macros
import SQL_Migrations
public import SQL_Test_Support

extension Delivery.Laws {
    struct Kept: Sendable {
        let id: Swift.String
        let headers: IETF.RFC.`9110`.Message.Headers
        let lines: Swift.String
        let body: [Byte]
        let text: Swift.String
    }
}

extension Delivery.Laws.Kept {
    static let forms: [(headers: IETF.RFC.`9110`.Message.Headers, lines: Swift.String, body: [Swift.UInt8], text: Swift.String)] = [
        ([], "", [], ""),
        ([.init(name: .contentType, value: .init(unchecked: "application/json"))], "Content-Type: application/json", [0x7B, 0x7D], "e30="),
        (
            [.init(name: .init(unchecked: "X-Note"), value: .init(unchecked: "a: b")), .init(name: .init(unchecked: "x-note"), value: .init(unchecked: ""))],
            "X-Note: a: b\nx-note: ",
            [0x00, 0xFF, 0x10, 0xFB],
            "AP8Q+w=="
        ),
    ]

    static let all = (0..<45).map { index in
        let form = forms[index % forms.count]
        return Self(id: "msg_\(index)", headers: form.headers, lines: form.lines, body: form.body.map(Byte.init(bitPattern:)), text: form.text)
    }

    static func written(_ rows: [Self]) -> [SQL.Expression<Void>] {
        rows.map { row in
            #sql(
                #"""
                INSERT INTO "messages" ("id", "owner", "destination", "method", "headers", "body", "due", "attempts", "accepted", "cancelled", "lease")
                VALUES (\#(bind: row.id), 'migrated', 'https://example.com/hook', 'POST', \#(bind: row.lines), \#(bind: row.text), 50, 4, 40, NULL, 0)
                """#,
                as: Void.self
            )
        }
    }
}

extension Delivery.Laws {
    public static func violations<Database>(migrating store: Delivery.Store<Database>) async -> [SQL_Test_Support::Laws.Violation] {
        let laws = SQL_Test_Support::Laws.Collector()
        let rows = Kept.all
        await laws.attempt("rows of the first version are written, and the second migrates them") { () async throws(SQL.Migrator<Database>.Error) in
            let migrator = Delivery_Schema.migrator(for: Database.self)
            try await migrator.migrate(store.database, before: "Delivery 2")
            do throws(ISO.`9075`.Error) {
                try await store.database.write { (connection: borrowing Database.Connection) throws(ISO.`9075`.Error) in
                    for statement in Kept.written(rows) { try statement.execute(connection) }
                }
            } catch {
                throw .database(error)
            }
            try await migrator.migrate(store.database)
        }
        let messages = Delivery.Messages(store.database, owner: .init("migrated"), now: { SQL_Test_Support::Laws.instant(100) }, name: { .init("") })
        for row in rows {
            let message = await laws.attempt("a message of the first version is found after the second") { () async throws(Delivery.Refusal) in
                try await messages.message(id: .init(row.id)).message
            }
            laws.expect("the second migration keeps the body of a message", message?.body, row.body)
            laws.expect("the second migration keeps the headers of a message", message?.headers, row.headers)
            laws.expect(
                "the second migration keeps the moments of a message",
                message.map { [$0.due, $0.accepted] },
                [SQL_Test_Support::Laws.instant(50), SQL_Test_Support::Laws.instant(40)]
            )
        }
        return laws.violations
    }
}
