import AppKit
import Foundation
import Testing

/// A mistyped SF Symbol name draws nothing and fails nothing, so every name the app's sources pass as a
/// `symbol:`, `systemName:` or `systemImage:` argument has to exist. Names passed without one of those
/// labels are not seen.
struct SymbolNameTests {
    private static let sources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Pinfocus")

    /// The string literals in each labelled argument, up to its comma: both sides of a `?:` count.
    static func symbolNames(in source: String) -> Set<String> {
        var names: Set<String> = []
        for argument in source.matches(of: #/(?:symbol|systemName|systemImage): ([^,\n]*)/#) {
            for literal in argument.1.matches(of: #/"([^"]+)"/#) {
                names.insert(String(literal.1))
            }
        }
        return names
    }

    @Test func everySymbolNameInTheSourcesExists() throws {
        let files = try #require(FileManager.default.enumerator(at: Self.sources, includingPropertiesForKeys: nil))
        var names: Set<String> = []
        for case let file as URL in files where file.pathExtension == "swift" {
            names.formUnion(Self.symbolNames(in: try String(contentsOf: file, encoding: .utf8)))
        }
        #expect(names.count >= 20, "The scan found the sources")
        for name in names.sorted() {
            #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, "\(name) exists")
        }
    }

    @Test func aTernaryGivesBothNames() {
        let line = #"CobaltRow(symbol: isMain ? "menubar.dock.rectangle" : "display", title: "Main display") {"#
        #expect(Self.symbolNames(in: line) == ["menubar.dock.rectangle", "display"])
    }
}
