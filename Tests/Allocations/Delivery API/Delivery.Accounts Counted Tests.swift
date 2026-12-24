#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Delivery
    import Delivery_API
    import Testing

    extension Allocations {
        @Test
        func `Each account route builds its description`() {
            Self.record("Delivery.Accounts.Limit.route", expected: 3) {
                Benchmark.consume(Delivery.Accounts.Limit.route)
            }
            Self.record("Delivery.Accounts.Open.route", expected: 2) {
                Benchmark.consume(Delivery.Accounts.Open.route)
            }
            Self.record("Delivery.Accounts.Renew.route", expected: 3) {
                Benchmark.consume(Delivery.Accounts.Renew.route)
            }
            Self.record("Delivery.Accounts.Usage.route", expected: 3) {
                Benchmark.consume(Delivery.Accounts.Usage.route)
            }
        }
    }
#endif
