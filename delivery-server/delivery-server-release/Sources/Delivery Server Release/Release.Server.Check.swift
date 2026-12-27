public import Release_Server

extension Release.Server.Check {
    public static var delivery: Release.Server.Check {
        get throws(Release.Server.Cause) {
            do {
                let usage: IETF.RFC.`3986`.URI.Path = ["accounts", "check", "usage"]
                let span: IETF.RFC.`3986`.URI.Query = ["from": "0", "to": "1"]
                return Release.Server.Check(
                    database: .init("delivery"),
                    variable: try .init("DELIVERY_DATABASE_URI"),
                    environment: [try .init("DELIVERY_ACCOUNTS_SECRET"): "only-for-the-check-of-the-image"],
                    requests: [
                        .init(path: ["v2", "keys"], status: 401),
                        .init(path: usage, query: span, status: 401),
                        .init(
                            path: usage,
                            query: span,
                            headers: [try IETF.RFC.`9110`.Field(name: "Authorization", value: "Bearer only-for-the-check-of-the-image")]
                        ),
                        .init(path: [], status: 404),
                    ],
                    replay: .init(
                        census: try IETF.RFC.`3986`.URI("https://rule.codes/hooks/census/replay"),
                        secret: .init(service: "census reading secret")
                    )
                )
            } catch {
                throw Release.Server.Cause("\(error)")
            }
        }
    }
}
