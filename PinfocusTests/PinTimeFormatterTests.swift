import PinfocusCore
import Testing
@testable import Pinfocus

struct PinTimeFormatterTests {
    @Test func clockRoundsUpToTheNextWholeSecond() {
        #expect(PinTimeFormatter.clock(25 * 60) == "25:00")
        #expect(PinTimeFormatter.clock(25 * 60 - 0.05) == "25:00")
        #expect(PinTimeFormatter.clock(1499) == "24:59")
        #expect(PinTimeFormatter.clock(0.4) == "00:01")
        #expect(PinTimeFormatter.clock(0) == "00:00")
        #expect(PinTimeFormatter.clock(-3) == "00:00")
        #expect(PinTimeFormatter.clock(100 * 60) == "100:00")
    }

    @Test func spokenTimeReadsNaturally() {
        #expect(PinTimeFormatter.spoken(12 * 60 + 30) == "12 minutes 30 seconds")
        #expect(PinTimeFormatter.spoken(60) == "1 minute")
        #expect(PinTimeFormatter.spoken(61) == "1 minute 1 second")
        #expect(PinTimeFormatter.spoken(45) == "45 seconds")
        #expect(PinTimeFormatter.spoken(0) == "0 seconds")
        #expect(PinTimeFormatter.spoken(25 * 60) == "25 minutes")
    }
}
