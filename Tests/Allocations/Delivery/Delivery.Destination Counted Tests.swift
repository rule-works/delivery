#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Delivery
    import Testing

    extension Allocations {
        @Test
        func `A destination keeps the address it parsed`() {
            Self.record("Delivery.Destination.init(_:)", expected: 2) {
                do { Benchmark.consume(try Delivery.Destination("https://example.com/hook")) } catch {}
            }
        }
    }
#endif
