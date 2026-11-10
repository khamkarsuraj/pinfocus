import CoreGraphics
import Testing
@testable import Pinfocus

struct PinDisplayRowTests {
    private let builtIn = PinDisplay(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982), name: "Built-in Retina Display")
    private let studio = PinDisplay(id: 2, frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440), name: "Studio Display")
    private let unnamed = PinDisplay(id: 3, frame: CGRect(x: -1440, y: 0, width: 1440, height: 900))

    @Test func mainDisplayComesFirstWithItsCorner() {
        let rows = PinDisplayRow.rows(for: [builtIn, studio], positions: [:], allDisplays: true)
        #expect(rows.map(\.name) == ["Built-in Retina Display", "Studio Display"])
        #expect(rows[0].isMain == true)
        #expect(rows[0].detail == "Main · Top-right")
        #expect(rows[1].isMain == false)
        #expect(rows[1].detail == "Top-right")
    }

    @Test func savedPositionsNameTheNearestCorner() {
        let positions: [DisplayID: CGPoint] = [1: CGPoint(x: 0.1, y: 0.2), 2: CGPoint(x: 0.9, y: 0.1)]
        let rows = PinDisplayRow.rows(for: [builtIn, studio], positions: positions, allDisplays: true)
        #expect(rows[0].detail == "Main · Bottom-left")
        #expect(rows[1].detail == "Bottom-right")
        #expect(PinDisplayRow.corner(of: CGPoint(x: 0.2, y: 0.9)) == "Top-left")
        #expect(PinDisplayRow.corner(of: nil) == "Top-right")
    }

    @Test func secondaryDisplaysSayWhenTheyCarryNoPin() {
        let rows = PinDisplayRow.rows(for: [builtIn, studio], positions: [:], allDisplays: false)
        #expect(rows[0].detail == "Main · Top-right")
        #expect(rows[1].detail == "No pin while All displays is off")
    }

    @Test func withAllDisplaysOffTheChosenDisplayCarriesThePin() {
        let positions: [DisplayID: CGPoint] = [2: CGPoint(x: 0.1, y: 0.1)]
        let rows = PinDisplayRow.rows(for: [builtIn, studio], positions: positions, allDisplays: false, singlePinDisplay: 2)
        #expect(rows[0].detail == "Main · No pin while All displays is off")
        #expect(rows[1].detail == "Bottom-left")
    }

    @Test func aChosenDisplayThatIsNotConnectedLeavesThePinOnTheMainDisplay() {
        let rows = PinDisplayRow.rows(for: [builtIn, studio], positions: [:], allDisplays: false, singlePinDisplay: 9)
        #expect(rows[0].detail == "Main · Top-right")
        #expect(rows[1].detail == "No pin while All displays is off")
    }

    @Test func aDisplayWithoutANameIsNumbered() {
        let rows = PinDisplayRow.rows(for: [builtIn, unnamed], positions: [:], allDisplays: true)
        #expect(rows[1].name == "Display 2")
    }
}
