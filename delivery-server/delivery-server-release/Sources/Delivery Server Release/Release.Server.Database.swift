public import Release_Server

extension Release.Server.Database {
    public static var delivery: Release.Server.Database {
        get throws(Release.Server.Cause) {
            do {
                return Release.Server.Database(
                    addon: "delivery-production-db",
                    schemas: [.init("public")],
                    backup: "Library/Application Support/delivery/backup",
                    variable: try .init("DELIVERY_DATABASE_URI")
                )
            } catch {
                throw Release.Server.Cause("\(error)")
            }
        }
    }
}
