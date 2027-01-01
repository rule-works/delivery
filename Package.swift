// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "delivery",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "Delivery", targets: ["Delivery"]),
        .library(name: "Delivery SQL", targets: ["Delivery SQL"]),
        .library(name: "Delivery Schema", targets: ["Delivery Schema"]),
        .library(name: "Delivery Store", targets: ["Delivery Store"]),
        .library(name: "Delivery Dispatch", targets: ["Delivery Dispatch"]),
        .library(name: "Delivery HTTP Client", targets: ["Delivery HTTP Client"]),
        .library(name: "Delivery QStash", targets: ["Delivery QStash"]),
        .library(name: "Delivery API", targets: ["Delivery API"]),
        .library(name: "Delivery Test Support", targets: ["Delivery Test Support"]),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/interface", branch: "main"),
        .package(url: "https://github.com/rule-codes/operation", branch: "main"),
        .package(url: "https://github.com/rule-codes/time", branch: "main"),
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/byte", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-3986", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-7519", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-4648", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-9110", branch: "main"),
        .package(url: "https://github.com/rule-codes/http", branch: "main"),
        .package(url: "https://github.com/rule-codes/http-router", branch: "main", traits: ["Interface", "JSON", "Bearer", "Time", "Either"]),
        .package(url: "https://github.com/rule-codes/upstash-publications", branch: "main"),
        .package(url: "https://github.com/rule-interfaces/upstash-qstash", branch: "main"),
        .package(url: "https://github.com/rule-codes/json", branch: "main", traits: ["Macros"]),
        .package(url: "https://github.com/rule-codes/coder", branch: "main", traits: ["Macros", "Syntax"]),
        .package(url: "https://github.com/rule-codes/ietf-rfc-6750", branch: "main"),
        .package(url: "https://github.com/rule-codes/nist-fips-180", branch: "main"),
        .package(url: "https://github.com/rule-codes/http-client", branch: "main", traits: ["Public"]),
        .package(url: "https://github.com/rule-codes/ip-address", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-1035", branch: "main"),
        .package(url: "https://github.com/rule-codes/domain-name-system", branch: "main"),
        .package(url: "https://github.com/rule-codes/sql", branch: "main", traits: ["IETF_RFC_3986", "IETF_RFC_9110", "NIST_FIPS_180", "Interface"]),
        .package(url: "https://github.com/rule-codes/secret", branch: "main", traits: ["JSON"]),
        .package(url: "https://github.com/rule-codes/throttle", branch: "main"),
        .package(url: "https://github.com/rule-codes/iso-9075-3", branch: "main", traits: ["Interface"]),
        .package(url: "https://github.com/rule-codes/iso-9075-11", branch: "main"),
        .package(url: "https://github.com/rule-codes/sqlite", branch: "main", traits: ["SQL"]),
        .package(url: "https://github.com/rule-codes/file-system", branch: "main", traits: ["Threads"]),
        .package(url: "https://github.com/rule-codes/lease", branch: "main"),
        .package(url: "https://github.com/rule-codes/product", branch: "main", traits: ["Macro"]),
        .package(url: "https://github.com/rule-codes/standard-library-extensions", branch: "main"),
    ],
    targets: [
        .target(
            name: "Delivery",
            dependencies: [
                .product(name: "Interface", package: "interface"),
                .product(name: "Time", package: "time"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Byte", package: "byte"),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986"),
                .product(name: "JSON", package: "json"),
                .product(name: "JSON Macros", package: "json"),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110"),
                .product(name: "HTTP", package: "http"),
                .product(name: "HTTP Client", package: "http-client"),
                .product(name: "HTTP Client Public", package: "http-client"),
                .product(name: "Secret", package: "secret"),
                .product(name: "Throttle", package: "throttle"),
                .product(name: "Product Macro", package: "product"),
            ]
        ),
        .target(
            name: "Delivery API",
            dependencies: [
                .target(name: "Delivery"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "HTTP", package: "http"),
                .product(name: "HTTP Router", package: "http-router"),
                .product(name: "HTTP Router Interface", package: "http-router"),
                .product(name: "HTTP Router JSON", package: "http-router"),
                .product(name: "HTTP Router Reply", package: "http-router"),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110"),
                .product(name: "JSON", package: "json"),
                .product(name: "JSON Macros", package: "json"),
                .product(name: "Coder", package: "coder"),
                .product(name: "Secret", package: "secret"),
                .product(name: "IETF RFC 9110 Additional Status Codes", package: "ietf-rfc-9110"),
            ]
        ),
        .testTarget(
            name: "Delivery API Tests",
            dependencies: [
                .target(name: "Delivery"),
                .target(name: "Delivery API"),
                .target(name: "Delivery Store"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Time", package: "time"),
                .product(name: "Byte", package: "byte"),
                .product(name: "HTTP", package: "http"),
                .product(name: "HTTP Router", package: "http-router"),
                .product(name: "HTTP Router Interface", package: "http-router"),
                .product(name: "HTTP Router JSON", package: "http-router"),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110"),
                .product(name: "SQLite", package: "sqlite"),
                .product(name: "SQLite SQL", package: "sqlite"),
                .product(name: "Secret", package: "secret"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ]
        ),
        .target(
            name: "Delivery SQL",
            dependencies: [
                .target(name: "Delivery"),
                .product(name: "Lease", package: "lease"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "SQL", package: "sql"),
                .product(name: "SQL Macros", package: "sql"),
                .product(name: "Time", package: "time"),
                .product(name: "Byte", package: "byte"),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986"),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110"),
                .product(name: "NIST FIPS 180", package: "nist-fips-180"),
                .product(name: "Secret", package: "secret"),
            ]
        ),
        .target(
            name: "Delivery Schema",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "SQL", package: "sql"),
                .product(name: "SQL Macros", package: "sql"),
                .product(name: "SQL Migrations", package: "sql"),
                .product(name: "ISO 9075-3", package: "iso-9075-3"),
                .product(name: "Byte", package: "byte"),
                .product(name: "IETF RFC 4648", package: "ietf-rfc-4648"),
            ],
            exclude: ["Migrations.lock"]
        ),
        .target(
            name: "Delivery Store",
            dependencies: [
                .target(name: "Delivery"),
                .product(name: "Cardinal", package: "cardinal"),
                .target(name: "Delivery SQL"),
                .target(name: "Delivery Schema"),
                .product(name: "Lease", package: "lease"),
                .product(name: "SQL", package: "sql"),
                .product(name: "SQL Interface", package: "sql"),
                .product(name: "SQL Migrations", package: "sql"),
                .product(name: "ISO 9075-3", package: "iso-9075-3"),
                .product(name: "Time", package: "time"),
                .product(name: "Secret", package: "secret"),
                .product(name: "Throttle", package: "throttle"),
            ]
        ),
        .target(
            name: "Delivery Dispatch",
            dependencies: [
                .target(name: "Delivery"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Interface", package: "interface"),
                .product(name: "Operation", package: "operation"),
            ]
        ),
        .target(
            name: "Delivery HTTP Client",
            dependencies: [
                .target(name: "Delivery"),
                .product(name: "HTTP", package: "http"),
                .product(name: "HTTP Client", package: "http-client"),
                .product(name: "HTTP Client Public", package: "http-client"),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110"),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986"),
                .product(name: "Byte", package: "byte"),
            ]
        ),
        .testTarget(
            name: "Delivery HTTP Client Tests",
            dependencies: [
                .target(name: "Delivery"),
                .target(name: "Delivery HTTP Client"),
                .product(name: "HTTP", package: "http"),
                .product(name: "HTTP Client", package: "http-client"),
                .product(name: "HTTP Client Public", package: "http-client"),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110"),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986"),
                .product(name: "IP Address", package: "ip-address"),
                .product(name: "IETF RFC 1035", package: "ietf-rfc-1035"),
                .product(name: "Domain Name System", package: "domain-name-system"),
                .product(name: "Byte", package: "byte"),
                .product(name: "Time", package: "time"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ]
        ),
        .target(
            name: "Delivery QStash",
            dependencies: [
                .target(name: "Delivery"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Interface", package: "interface"),
                .product(name: "Operation", package: "operation"),
                .product(name: "Upstash", package: "upstash-publications"),
                .product(name: "Upstash QStash", package: "upstash-qstash"),
                .product(name: "HTTP", package: "http"),
                .product(name: "HTTP Router", package: "http-router"),
                .product(name: "HTTP Router Interface", package: "http-router"),
                .product(name: "IETF RFC 9110 Additional Status Codes", package: "ietf-rfc-9110"),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110"),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986"),
                .product(name: "IETF RFC 7519", package: "ietf-rfc-7519"),
                .product(name: "Byte", package: "byte"),
                .product(name: "Time", package: "time"),
                .product(name: "IETF RFC 6750", package: "ietf-rfc-6750"),
                .product(name: "Secret", package: "secret"),
            ]
        ),
        .testTarget(
            name: "Delivery Dispatch Tests",
            dependencies: [
                .target(name: "Delivery"),
                .target(name: "Delivery Dispatch"),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110"),
                .product(name: "Interface", package: "interface"),
                .product(name: "Interface Test Support", package: "interface"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Time", package: "time"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ]
        ),
        .testTarget(
            name: "Delivery QStash Tests",
            dependencies: [
                .target(name: "Delivery"),
                .product(name: "Interface", package: "interface"),
                .product(name: "Interface Test Support", package: "interface"),
                .target(name: "Delivery Store"),
                .target(name: "Delivery QStash"),
                .target(name: "Delivery Dispatch"),
                .target(name: "Delivery HTTP Client"),
                .product(name: "IETF RFC 9110 Additional Status Codes", package: "ietf-rfc-9110"),
                .product(name: "HTTP Client", package: "http-client"),
                .product(name: "HTTP Client Public", package: "http-client"),
                .product(name: "IP Address", package: "ip-address"),
                .product(name: "IETF RFC 1035", package: "ietf-rfc-1035"),
                .product(name: "Domain Name System", package: "domain-name-system"),
                .product(name: "Upstash", package: "upstash-publications"),
                .product(name: "Upstash QStash", package: "upstash-qstash"),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986"),
                .product(name: "HTTP", package: "http"),
                .product(name: "HTTP Router", package: "http-router"),
                .product(name: "HTTP Router Interface", package: "http-router"),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110"),
                .product(name: "Secret", package: "secret"),
                .product(name: "SQLite", package: "sqlite"),
                .product(name: "SQLite SQL", package: "sqlite"),
                .product(name: "Byte", package: "byte"),
                .product(name: "Time", package: "time"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ]
        ),
        .target(
            name: "Delivery Test Support",
            dependencies: [
                .target(name: "Delivery"),
                .target(name: "Delivery Store"),
                .target(name: "Delivery Dispatch"),
                .product(name: "Time Test Support", package: "time"),
                .product(name: "Byte Test Support", package: "byte"),
                .product(name: "SQL Test Support", package: "sql"),
            ]
        ),
        .testTarget(
            name: "Delivery Tests",
            dependencies: [
                .target(name: "Delivery")
            ]
        ),
        .testTarget(
            name: "Delivery Schema Tests",
            dependencies: [
                .target(name: "Delivery Schema"),
                .product(name: "SQL", package: "sql"),
                .product(name: "SQL Macros", package: "sql"),
                .product(name: "SQL Migrations", package: "sql"),
                .product(name: "SQL Test Support", package: "sql"),
                .product(name: "SQLite", package: "sqlite"),
                .product(name: "SQLite SQL", package: "sqlite"),
                .product(name: "File System", package: "file-system"),
                .product(name: "ISO 9075-11", package: "iso-9075-11"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ],
            exclude: ["__Snapshots__"]
        ),
        .testTarget(
            name: "Delivery Store Tests",
            dependencies: [
                .target(name: "Delivery"),
                .target(name: "Delivery SQL"),
                .product(name: "SQL", package: "sql"),
                .product(name: "ISO 9075-3", package: "iso-9075-3"),
                .target(name: "Delivery Store"),
                .target(name: "Delivery Test Support"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Throttle", package: "throttle"),
                .product(name: "Time", package: "time"),
                .product(name: "SQLite", package: "sqlite"),
                .product(name: "SQLite SQL", package: "sqlite"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
