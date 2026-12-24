import AppKit
import SwiftUI

struct Effect: Identifiable {
    let id: Int
    let name: String
    let note: String
    static let all: [Effect] = [
        .init(id: 0, name: "Veil", note: "A membrane held between low and high"),
        .init(id: 1, name: "Bloom", note: "Ink released into water, one ring every two beats"),
        .init(id: 2, name: "Coil", note: "One long body, the spectrum along its length"),
        .init(id: 3, name: "Ink", note: "Pigment lit from inside, pushed by the low end"),
        .init(id: 4, name: "Harp", note: "Sixteen strings, struck and left to ring"),
        .init(id: 5, name: "Fathom", note: "Sunlight bent through the surface onto the seabed"),
        .init(id: 6, name: "Quicksilver", note: "Liquid metal standing up into the shape of the note"),
        .init(id: 7, name: "Corona", note: "An eclipse, its light streaming out on the wind"),
        .init(id: 8, name: "Boreal", note: "Curtains of light folding away over a still lake")
    ]
}

struct ColourWorld: Identifiable {
    let id: Int
    let name: String
    private let ramp: [SIMD3<Double>]

    /// The four stops the shaders mix between, darkest first: `paletteStops` in
    /// Effects.metal. Native has none of its own; R turns it.
    func colors(seed: Float) -> [Color] {
        (id == 0 ? Self.native(seed: Double(seed)) : ramp).map { Color(red: $0.x, green: $0.y, blue: $0.z) }
    }

    /// `nativeRamp` in Effects.metal.
    static func native(seed: Double) -> [SIMD3<Double>] {
        let turn = (seed * 0.137 + 0.08).truncatingRemainder(dividingBy: 1)
        return [SIMD3(0.022, 0.018, 0.026)] + [0, 0.34, 0.66].map { offset in
            let c = SIMD3([0, 0.33, 0.67].map { 0.5 + 0.5 * cos(2 * .pi * (turn + offset + $0)) })
            return c / max(c.max(), 1e-4)
        }
    }

    static let all: [ColourWorld] = {
        let names = ["Native", "Ember", "Glacier", "Nocturne", "Iris", "Cinder", "Peony", "Verdigris", "Absinthe", "Tide", "Copper", "Bruise", "Aurora"]
        let stops: [[UInt32]] = [[], [0x0a0304,0xe0341a,0xe8c22a,0x3fa8d8], [0x01070f,0x2c66d8,0x84c6ee,0xe06090], [0x03040e,0x7a2f90,0x5468e0,0xe8d070], [0x0a041a,0x2f56c8,0xa050e0,0x7fd8c0], [0x050610,0x2f5fb0,0xe07040,0xd8d060], [0x12030c,0xc04a18,0xf0689c,0x60c0b0], [0x021009,0x9a5420,0x30bd9c,0xb060d0], [0x050c06,0x4a9a3a,0xd8d040,0xe06850], [0x01080c,0x3a3fa8,0x1f9fc0,0xf0905a], [0x0a0604,0xa04018,0xe0a040,0x5fb0e0], [0x04061a,0x5a20a0,0xd03070,0xf0b040], [0x05030f,0x5020a0,0x22a86a,0xe8d060]]
        return names.enumerated().map { index, name in
            ColourWorld(id: index, name: name, ramp: stops[index].map {
                SIMD3(Double(($0 >> 16) & 255), Double(($0 >> 8) & 255), Double($0 & 255)) / 255
            })
        }
    }()
}

@MainActor
final class Instrument: ObservableObject {
    @Published var effect: Int { didSet { UserDefaults.standard.set(effect, forKey: "effect") } }
    @Published var palette: Int { didSet { UserDefaults.standard.set(palette, forKey: "palette") } }
    @Published var speed: Float = 1
    @Published var intensity: Float = 1
    @Published var grain: Float = 0.65
    @Published var quality: Float = 1
    /// A new composition, and new Native colours, every launch.
    @Published var seed = Float.random(in: 1...41)
    @Published var controls = true
    @Published var opening = true
    @Published var nowPlaying = true
    @Published var showHelp = false
    @Published var showSettings = false
    @Published var rendererError: String?
    let audio = AudioController()
    let spotify = SpotifyController()

    init() {
        // Clamped, not reset: Boreal is last, and was saved as the tenth.
        effect = min(Effect.all.count - 1, max(0, UserDefaults.standard.integer(forKey: "effect")))
        palette = min(ColourWorld.all.count - 1, max(0, UserDefaults.standard.integer(forKey: "palette")))
    }
    func nextEffect(_ step: Int = 1) { effect = (effect + step + Effect.all.count) % Effect.all.count }
    func nextPalette(_ step: Int = 1) { palette = (palette + step + ColourWorld.all.count) % ColourWorld.all.count }
    func recompose() { seed = Float.random(in: 0.1...100) }
    func fullscreen() { NSApp.keyWindow?.toggleFullScreen(nil) }
    func playPause() { if audio.source == .file { audio.togglePlayback() } else { spotify.command("playpause") } }
}
