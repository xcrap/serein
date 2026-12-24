import SwiftUI
import UniformTypeIdentifiers

struct InstrumentView: View {
    @ObservedObject var instrument: Instrument
    @ObservedObject var audio: AudioController
    @ObservedObject var spotify: SpotifyController
    @State private var dropTarget = false
    @State private var paletteOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var effect: Effect { Effect.all[instrument.effect] }
    private var chromeVisible: Bool { instrument.controls && !instrument.opening }
    private var hasTrack: Bool { audio.source == .file || (spotify.connected && !spotify.title.isEmpty) }

    var body: some View {
        GeometryReader { geometry in
            let pad = min(52.0, max(26.0, geometry.size.width * 0.034))
            ZStack {
                Color(red: 0.02, green: 0.02, blue: 0.024)
                MetalCanvas(instrument: instrument).accessibilityHidden(true)
                // The image owns the whole window. Text casts its own shadow;
                // no scrim, panel, or footer obscures the artwork.
                VStack {
                    header
                        .opacity(chromeVisible ? 1 : 0)
                        .allowsHitTesting(chromeVisible)
                        .accessibilityHidden(!chromeVisible)
                    Spacer(minLength: 24)
                    VStack(alignment: .leading, spacing: 34) {
                        if instrument.nowPlaying && !instrument.opening && hasTrack {
                            nowPlaying
                                .frame(maxWidth: min(420, geometry.size.width * 0.46), alignment: .leading)
                                .transition(.opacity)
                        }
                        // Hidden controls leave the layout rather than just going
                        // transparent, so what is playing settles into the corner
                        // instead of floating over the space they left.
                        if chromeVisible {
                            controls(width: geometry.size.width - pad * 2)
                                .frame(maxWidth: .infinity)
                                .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, pad)
                .padding(.top, max(44, pad))
                .padding(.bottom, max(20, pad * 0.6))
                if instrument.opening { opening(width: geometry.size.width).transition(.opacity) }
                if dropTarget {
                    Color.black.opacity(0.6).allowsHitTesting(false)
                    Text("Drop an audio file").font(SereinType.ui(24, weight: 350))
                }
                if let error = instrument.rendererError {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("The light could not start").font(SereinType.ui(24))
                        Text(error).font(SereinType.ui(13)).textSelection(.enabled)
                    }.padding(36).frame(maxWidth: 550).background(.black.opacity(0.9))
                }
            }
            .foregroundStyle(SereinType.ink)
        }
        .ignoresSafeArea()
        .background(KeyboardInput(instrument: instrument))
        .onAppear { if reduceMotion { instrument.speed = 0 } }
        .onChange(of: audio.source) { _, source in
            if source != .resting { instrument.opening = false }
        }
        // The sentence that explains a refusal lives with the controls.
        .onChange(of: audio.denied) { _, denied in if denied { instrument.controls = true } }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8), value: chromeVisible)
        .animation(reduceMotion ? nil : .easeInOut(duration: 1.2), value: instrument.opening)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: instrument.nowPlaying)
        .onDrop(of: [UTType.fileURL], isTargeted: $dropTarget) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: NSURL.self) { object, _ in
                guard let url = object as? URL else { return }
                Task { @MainActor in
                    instrument.opening = false
                    await audio.start(.file, url: url)
                }
            }
            return true
        }
        .sheet(isPresented: $instrument.showHelp) { help }
        .alert("Sound needs your attention", isPresented: Binding(get: { audio.error != nil || spotify.error != nil }, set: { if !$0 { audio.error = nil; spotify.error = nil } })) {
            Button("OK", role: .cancel) { audio.error = nil; spotify.error = nil }
        } message: { Text(audio.error ?? spotify.error ?? "") }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 32) {
            VStack(alignment: .leading, spacing: 10) {
                Text("SEREIN").font(SereinType.ui(14, weight: 600)).tracking(3.64).inked(0.94)
                Rectangle().fill(SereinType.ink.opacity(0.16)).frame(width: 26, height: 1)
                // Names are letterspaced capitals; anything that is a sentence
                // is set as one.
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(effect.name.uppercased()).font(SereinType.mono(10.5, weight: 600)).tracking(1.6).inked(0.86)
                    Text(effect.note).font(SereinType.ui(12.5)).inked(0.68, sentence: true)
                }.lineLimit(1)
                    .id(effect.id).transition(.opacity)
                    .animation(.easeInOut(duration: 0.7), value: effect.id)
            }
            Spacer(minLength: 0)
            HStack(spacing: 14) {
                Button { paletteOpen.toggle() } label: {
                    HStack(spacing: 11) {
                        WorldRamp(world: ColourWorld.all[instrument.palette], seed: instrument.seed).frame(width: 34, height: 3)
                        Text(ColourWorld.all[instrument.palette].name.uppercased())
                    }
                }.buttonStyle(QuietButtonStyle(size: 10.5, reach: 8)).help("Colour worlds · C")
                    .accessibilityLabel("Colour world").accessibilityValue(ColourWorld.all[instrument.palette].name)
                    .popover(isPresented: $paletteOpen, arrowEdge: .bottom) { palettes }
                Menu {
                    Button("Recompose") { instrument.recompose() }
                    Button("Tune…") { instrument.showSettings = true }
                    Button("Full Screen") { instrument.fullscreen() }
                    Button("Hide Controls") { instrument.controls = false }
                    Button("Keyboard Shortcuts") { instrument.showHelp = true }
                    Divider()
                    Button("Stop Listening") { Task { await audio.start(.resting) } }
                } label: { Text("···").font(SereinType.ui(17)).tracking(3).foregroundStyle(SereinType.ink.opacity(0.7)) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .shadow(color: .black, radius: 3).shadow(color: .black, radius: 6)
                .padding(8).contentShape(Rectangle()).padding(.trailing, -8)
                .accessibilityLabel("More")
                .help("Recompose, tune, full screen, and keys")
                .popover(isPresented: $instrument.showSettings) { settings }
            }.padding(.top, -8)
        }
    }

    private func controls(width: CGFloat) -> some View {
        VStack(spacing: 7) {
            // The original presets retain their quiet, typographic navigation.
            // A compact window wraps into two balanced rows instead of cards.
            ViewThatFits(in: .horizontal) {
                presetRow(Effect.all, gap: 27)
                presetRow(Effect.all, gap: 15)
                VStack(spacing: 4) {
                    presetRow(Array(Effect.all.prefix((Effect.all.count + 1) / 2)), gap: 27)
                    presetRow(Array(Effect.all.dropFirst((Effect.all.count + 1) / 2)), gap: 27)
                }
            }
            // What it hears, one at a time; then, apart, the Spotify link, which
            // only names the track. Side by side they read as three sources.
            HStack(spacing: 0) {
                sourceButton("System audio", on: audio.source == .system, help: "Hear whatever this Mac is playing · L") {
                    Task { await audio.start(audio.source == .system ? .resting : .system) }
                }
                sourceButton("File", on: audio.source == .file, help: "Open an audio file · O") { audio.openFile() }
                Rectangle().fill(SereinType.ink.opacity(0.34)).frame(width: 1, height: 10).padding(.horizontal, 14)
                sourceButton("Spotify titles", on: spotify.connected, help: "Track titles and playback keys from Spotify · S") { spotify.toggle() }
            }.disabled(audio.busy)
            listeningLine.frame(height: 18)
        }
    }

    private func sourceButton(_ name: String, on: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(name.uppercased(), action: action)
            .buttonStyle(QuietButtonStyle(selected: on, reach: 14))
            .help(help)
            .accessibilityLabel(name)
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Says what the instrument is waiting for, and nothing once it can hear.
    /// Its height is always kept, so the rows above never move.
    private var listeningLine: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let line = listening
            HStack(spacing: 12) {
                Text(line).font(SereinType.ui(12.5, weight: 420)).lineLimit(1).inked(0.78, sentence: true)
                if audio.denied {
                    Button { if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(url) } } label: {
                        Text("Open Settings").font(SereinType.ui(12.5, weight: 600)).tracking(0).underline()
                    }.buttonStyle(QuietButtonStyle(selected: true))
                }
            }
            .id(line).transition(.opacity)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: line)
        }
    }

    private var listening: String {
        if audio.denied { return "macOS isn’t letting Serein hear this Mac." }
        if audio.busy && audio.pending == .system { return "Connecting to this Mac’s audio…" }
        switch audio.source {
        case .resting:
            return spotify.connected
                ? "Spotify names the track. Choose System Audio to see it."
                : "At rest. System Audio follows whatever this Mac is playing."
        case .system:
            guard audio.isSilent else { return "" }
            return spotify.connected && !spotify.playing ? "Listening. Spotify is paused." : "Listening. Nothing is playing on this Mac."
        case .file:
            return audio.isPlaying ? "" : audio.hasEnded ? "Finished. Space plays it again." : "Paused. Space plays it."
        }
    }

    private func presetRow(_ effects: [Effect], gap: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(effects) { item in
                Button(item.name.uppercased()) { instrument.effect = item.id }
                    .buttonStyle(QuietButtonStyle(selected: instrument.effect == item.id, reach: gap / 2))
                    .fixedSize()
                    .help("\(item.note) · \((item.id + 1) % 10)")
                    .accessibilityLabel(item.name)
                    .accessibilityAddTraits(instrument.effect == item.id ? .isSelected : [])
            }
        }.fixedSize()
    }

    private var nowPlaying: some View {
        let useSpotify = spotify.connected && audio.source != .file
        return VStack(alignment: .leading, spacing: 7) {
            Button { instrument.playPause() } label: {
                Text(useSpotify ? spotify.title : audio.title)
                    .font(SereinType.ui(22, weight: 600)).tracking(-0.3).lineLimit(1)
            }.buttonStyle(QuietButtonStyle(selected: true)).padding(.vertical, -4).help("Play / pause · Space")
            Text(useSpotify ? spotify.artist : audio.subtitle)
                .font(SereinType.ui(13, weight: 500)).lineLimit(1).inked(0.74, sentence: true)
            if audio.source == .file {
                TimelineView(.periodic(from: .now, by: 0.4)) { _ in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(SereinType.ink.opacity(0.1))
                        Rectangle().fill(SereinType.ink.opacity(0.55))
                            .frame(width: 220 * min(1, audio.position / max(1, audio.duration)))
                    }.frame(width: 220, height: 1).padding(.top, 4).shadow(color: .black.opacity(0.8), radius: 6)
                }.accessibilityLabel("Playback progress")
            }
        }
    }

    private func opening(width: CGFloat) -> some View {
        ZStack {
            RadialGradient(colors: [.black.opacity(0.12), Color(red: 0.02, green: 0.02, blue: 0.024).opacity(0.82)],
                center: .center, startRadius: 0, endRadius: width * 0.65)
                .contentShape(Rectangle()).onTapGesture { instrument.opening = false }
            VStack(spacing: 40) {
                let size = min(136, max(54, width * 0.1))
                Text("SEREIN").font(SereinType.ui(size, weight: 150)).tracking(size * 0.42)
                    .padding(.leading, size * 0.42)
                    .shadow(color: .black.opacity(0.85), radius: 35)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 28) {
                    Button("SYSTEM AUDIO") {
                        instrument.opening = false
                        Task { await audio.start(.system) }
                    }.help("Let Spotify and your Mac's audio drive the light")
                    Button("ENTER") { instrument.opening = false }.help("Enter the quiet field")
                }.font(SereinType.ui(11, weight: 500)).tracking(2.2)
                    .buttonStyle(OpeningButtonStyle())
            }
        }
    }

    /// Stays open, so worlds can be tried against the music one after another.
    private var palettes: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("COLOUR WORLDS").font(SereinType.mono(10.5)).tracking(1.6).foregroundStyle(.secondary).padding(.bottom, 9)
            ForEach(ColourWorld.all) { world in
                let selected = world.id == instrument.palette
                Button { instrument.palette = world.id } label: {
                    HStack(spacing: 16) {
                        WorldRamp(world: world, seed: instrument.seed).frame(width: 104, height: 14)
                        Text(world.name).font(SereinType.ui(13, weight: selected ? 650 : 450))
                    }.frame(width: 204, height: 32, alignment: .leading)
                }.buttonStyle(WorldButtonStyle(selected: selected))
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }.padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 14)
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Tune the instrument").font(SereinType.ui(14, weight: 600))
            tuning("Motion", value: $instrument.speed, range: 0...2)
            tuning("Response", value: $instrument.intensity, range: 0.3...2)
            tuning("Grain", value: $instrument.grain, range: 0...1)
            tuning("Resolution", value: $instrument.quality, range: 0.5...1)
            Text("Set Motion to zero for a still composition. Sound continues to change its light.")
                .font(SereinType.ui(12)).foregroundStyle(.secondary)
            Button("Reset") { instrument.speed = 1; instrument.intensity = 1; instrument.grain = 0.65; instrument.quality = 1 }
        }.padding(24).frame(width: 290)
    }

    private func tuning(_ title: String, value: Binding<Float>, range: ClosedRange<Float>) -> some View {
        VStack(spacing: 7) {
            HStack { Text(title); Spacer(); Text(String(format: "%.0f%%", value.wrappedValue * 100)).monospacedDigit().foregroundStyle(.secondary) }.font(SereinType.ui(12))
            Slider(value: value, in: range).accessibilityLabel(title)
        }
    }

    private var help: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Serein").font(SereinType.ui(28, weight: 300))
            Text("Give it sound. It answers in light.").foregroundStyle(.secondary)
            Grid(alignment: .leading, horizontalSpacing: 32, verticalSpacing: 10) {
                ForEach([(Effect.all.count > 9 ? "1–9, 0" : "1–\(Effect.all.count)", "Choose an effect"), ("N", "Next effect"), ("C / ⇧C", "Next / previous colour world"), ("L / O", "System audio / file"), ("Space", "Play / pause file or Spotify"), ("S", "Connect / disconnect Spotify desktop"), ("← / →", "Previous / next Spotify track"), ("R", "Recompose"), ("F", "Full screen"), ("U / T", "Toggle controls / now playing"), ("H", "Keyboard shortcuts")], id: \.0) { key, action in
                    GridRow { Text(key).font(SereinType.mono(11)); Text(action).font(SereinType.ui(12)).foregroundStyle(.secondary) }
                }
            }
            Text("Play Spotify and choose System audio to sync the visuals. The optional Spotify connection adds track titles and playback controls. All audio analysis stays on your Mac.")
                .font(SereinType.ui(12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack { Spacer(); Button("Done") { instrument.showHelp = false }.keyboardShortcut(.defaultAction) }
        }.padding(32).frame(width: 470)
    }
}


private extension View {
    /// Dim text over a live image. A shadow takes its caster's opacity, so 40%
    /// ink cast a 40% shadow: the faintest words had the least behind them. The
    /// shade here is cast by a solid copy underneath. Over dark it is invisible;
    /// over light it is only as wide as the word. A sentence takes the lighter
    /// one: at full strength its words' shades join into a band.
    func inked(_ level: Double, sentence: Bool = false) -> some View { modifier(Inked(level: level, sentence: sentence)) }
}

private struct Inked: ViewModifier {
    let level: Double
    let sentence: Bool
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        content
            .foregroundStyle(SereinType.ink.opacity(contrast == .increased ? max(0.92, level) : level))
            .background {
                content.foregroundStyle(.black)
                    .shadow(color: .black, radius: sentence ? 1.5 : 3)
                    .shadow(color: .black.opacity(sentence ? 0.8 : 1), radius: sentence ? 5 : 3)
                    .shadow(color: .black.opacity(sentence ? 0.6 : 1), radius: sentence ? 12 : 6)
                    .accessibilityHidden(true)
            }
    }
}

private struct QuietButtonStyle: ButtonStyle {
    var selected = false
    var size: CGFloat = 11.5
    /// Clear space on each side that still belongs to the word.
    var reach: CGFloat = 0
    func makeBody(configuration: Configuration) -> some View {
        QuietLabel(configuration: configuration, style: self)
    }
    private struct QuietLabel: View {
        let configuration: ButtonStyle.Configuration
        let style: QuietButtonStyle
        @State private var hovered = false
        @Environment(\.colorSchemeContrast) private var contrast
        var body: some View {
            configuration.label
                // Monospaced: the chosen word gains weight without gaining width.
                .font(SereinType.mono(style.size, weight: style.selected ? 700 : 450)).tracking(1.6)
                .underline(style.selected && contrast == .increased)
                .inked(configuration.isPressed ? 0.75 : style.selected ? 1 : hovered ? 0.88 : 0.68)
                .padding(.vertical, 8).padding(.horizontal, style.reach)
                .contentShape(Rectangle())
                .onHover { hovered = $0 }
                .animation(.easeOut(duration: 0.26), value: hovered)
                .animation(.easeInOut(duration: 0.4), value: style.selected)
        }
    }
}

/// The colours a world mixes between, dark to light, as the shaders do.
private struct WorldRamp: View {
    let world: ColourWorld
    let seed: Float
    var body: some View {
        LinearGradient(colors: world.colors(seed: seed), startPoint: .leading, endPoint: .trailing)
            .clipShape(RoundedRectangle(cornerRadius: 1.5)).accessibilityHidden(true)
    }
}

/// Rows in a popover sit on a material, and need no shade.
private struct WorldButtonStyle: ButtonStyle {
    let selected: Bool
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration, selected: selected) }
    private struct Row: View {
        let configuration: ButtonStyle.Configuration
        let selected: Bool
        @State private var hovered = false
        var body: some View {
            configuration.label
                .foregroundStyle(SereinType.ink.opacity(selected || hovered || configuration.isPressed ? 1 : 0.68))
                .contentShape(Rectangle()).onHover { hovered = $0 }
        }
    }
}

private struct OpeningButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(SereinType.ink.opacity(configuration.isPressed ? 1 : 0.85))
            .padding(.horizontal, 24).padding(.vertical, 13)
            .background(Color(red: 0.025, green: 0.025, blue: 0.035).opacity(0.62), in: Capsule())
            .overlay(Capsule().stroke(SereinType.ink.opacity(configuration.isPressed ? 0.45 : 0.18), lineWidth: 1))
    }
}
