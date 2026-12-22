import Delivery
import Testing
import Throttle

@Suite struct `Delivery.Backoff Tests` {
    @Test func `the standard wait is ten seconds first and at most an hour`() {
        #expect(Delivery.Backoff.standard.delay(after: 1) == .seconds(10))
        #expect(Delivery.Backoff.standard.delay(after: 40) == .seconds(3600))
    }
}
