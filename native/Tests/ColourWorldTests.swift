import AppKit
import SwiftUI
import XCTest
@testable import Serein

/// The picker draws its own copy of each world's colours. This holds that copy
/// to the shader's, in the same order.
final class ColourWorldTests: XCTestCase {
    func testSwatchesAreTheColoursTheShadersUse() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Serein/Resources/Effects.metal")
        let source = try String(contentsOf: file, encoding: .utf8)
        let start = try XCTUnwrap(source.range(of: "paletteStops[] = {"))
        let table = source[start.upperBound..<(try XCTUnwrap(source.range(of: "};", range: start.upperBound..<source.endIndex))).lowerBound]
        let stops = try table.matches(of: Regex("float3\\(([0-9.]+), ([0-9.]+), ([0-9.]+)\\)")).map { match in
            try (1...3).map { try XCTUnwrap(match.output[$0].substring.flatMap { Double($0) }) }
        }
        // Native is computed from the seed, so the table starts at the second world.
        XCTAssertEqual(stops.count, (ColourWorld.all.count - 1) * 4)

        for world in ColourWorld.all {
            let swatch = world.colors(seed: 2.618)
            XCTAssertEqual(swatch.count, 4, world.name)
            guard world.id > 0, swatch.count == 4 else { continue }
            for (index, colour) in swatch.enumerated() {
                let c = try XCTUnwrap(NSColor(colour).usingColorSpace(.sRGB)), shader = stops[(world.id - 1) * 4 + index]
                for (mine, theirs) in zip([c.redComponent, c.greenComponent, c.blueComponent], shader) {
                    XCTAssertEqual(Double(mine), theirs, accuracy: 0.003, "\(world.name), stop \(index)")
                }
            }
        }
    }
}
