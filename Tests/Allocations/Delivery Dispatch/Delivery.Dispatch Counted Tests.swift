#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Cardinal
    import Delivery
    import Delivery_Dispatch
    import Testing

    extension Allocations {
        @Test
        func `The dispatch program is built before it runs`() {
            let limit = Cardinal(10)
            Self.record("Delivery.Dispatch.program(limit:)", expected: 10) {
                Benchmark.consume(Delivery.Dispatch.program(limit: limit))
            }
        }
    }
#endif
