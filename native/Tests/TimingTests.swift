import XCTest
import AVFoundation
@testable import Serein

/// What the picture is told, and when: tempo and beat, held notes, and a file
/// followed as it plays.
final class TimingTests: XCTestCase {
    /// A drum kit over a quiet chord, with hits given in beats of a 4-beat bar.
    private func drums(bpm: Double, kicks: [Double], snares: [Double], hats: [Double], seconds: Double, rate: Double = 44100) -> [Float] {
        let count = Int(seconds * rate), beat = 60 / bpm
        var seed: UInt32 = 7
        func noise() -> Float { seed = seed &* 1664525 &+ 1013904223; return Float(seed >> 8) / Float(1 << 23) - 1 }
        func tone(_ hz: Float, _ t: Float) -> Float { sin(2 * .pi * hz * t) }
        var samples = (0..<count).map { i in Float(0.04) * (tone(220, Float(i) / Float(rate)) + tone(330, Float(i) / Float(rate))) }
        func place(_ hits: [Double], length: Double, _ voice: (Float) -> Float) {
            for bar in 0...Int(seconds / (4 * beat)) {
                for hit in hits {
                    let start = Int((Double(bar) * 4 + hit) * beat * rate)
                    for i in 0..<Int(length * rate) where start + i < count { samples[start + i] += voice(Float(i) / Float(rate)) }
                }
            }
        }
        place(kicks, length: 0.25) { 0.6 * exp(-$0 / 0.06) * tone(45 + 75 * exp(-$0 / 0.03), $0) }
        place(snares, length: 0.25) { 0.22 * exp(-$0 / 0.07) * (tone(190, $0) + 1.6 * noise()) }
        place(hats, length: 0.1) { 0.1 * exp(-$0 / 0.025) * (noise() + tone(9100, $0) + tone(11300, $0)) }
        return samples
    }

    private func write(_ samples: [Float], rate: Double = 44100) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
        return url
    }

    /// Every beat of 128 BPM house used to read as 64, a snare on every other
    /// beat making two beats match better than one; hats between the beats of a
    /// slow song must not double it either. And the pulse has to sit on the beat:
    /// it used to settle a tenth of a second after it.
    func testTempoAndPulseLandOnTheBeat() {
        let eighths = stride(from: 0.0, to: 4, by: 0.5).map { $0 }
        for (bpm, kicks, hats) in [(128.0, [0.0, 1, 2, 3], [0.5, 1.5, 2.5, 3.5]), (112, [0, 1, 2, 3], [0.5, 1.5, 2.5, 3.5]), (70, [0, 2], eighths)] {
            let seconds = 16.0, rate = 44100.0
            let samples = drums(bpm: bpm, kicks: kicks, snares: [1, 3], hats: hats, seconds: seconds)
            let analyzer = AudioAnalyzer()
            var worst = 0.0
            for start in stride(from: 0, to: samples.count - 512, by: 512) {
                analyzer.consume(Array(samples[start..<start + 512]), sampleRate: rate)
                let now = Double(start + 512) / rate, sinceBeat = now.truncatingRemainder(dividingBy: 60 / bpm)
                guard now > 12, sinceBeat < 512 / rate else { continue }
                let f = analyzer.snapshot()
                var phase = Double(f.beat) - sinceBeat * Double(f.beatRate)
                phase -= phase.rounded()
                worst = max(worst, abs(phase) / Double(f.beatRate))
            }
            XCTAssertEqual(Double(analyzer.snapshot().bpm), bpm, accuracy: 1.5)
            XCTAssertLessThan(worst, 0.045, "at \(bpm) BPM the pulse peaked \(worst) s off the beat")
        }
    }

    /// The gain's floor used to climb to meet a held chord, which faded from the
    /// picture within a minute while it was still sounding.
    func testAHeldChordStaysLitAndSilenceStaysDark() {
        for amplitude in [Float(0.12), 0.012] {
            let analyzer = AudioAnalyzer(), rate: Float = 48000
            for block in 0..<Int(60 * rate / 4096) {
                analyzer.consume((0..<4096).map { i in
                    let t = Float((Double(block * 4096 + i) / Double(rate)).truncatingRemainder(dividingBy: 1))
                    return amplitude * (sin(2 * .pi * 220 * t) + sin(2 * .pi * 277 * t) + sin(2 * .pi * 330 * t))
                }, sampleRate: Double(rate))
            }
            let held = analyzer.snapshot()
            XCTAssertGreaterThan(held.level, 0.85, "a chord held for a minute at \(amplitude)")
            XCTAssertGreaterThan(held.bands[2], 0.85)
            analyzer.consume([Float](repeating: 0, count: 48000 * 3), sampleRate: Double(rate))
            XCTAssertLessThan(analyzer.snapshot().level, 0.01)
            XCTAssertLessThan(analyzer.snapshot().bands.max() ?? 1, 0.01)
        }
    }

    /// Followed frame by frame, a file must reach the analyser whole, in order
    /// and once, through a pause and a jump.
    func testFileListenerReadsEverythingOnceAndFollowsAJump() throws {
        // Hats every eighth of a second, 32 in the four seconds followed.
        let sixteenths = stride(from: 0.0, to: 4, by: 0.25).map { $0 }
        let samples = drums(bpm: 120, kicks: [0, 1, 2, 3], snares: [], hats: sixteenths, seconds: 5)
        let url = try write(samples)
        defer { try? FileManager.default.removeItem(at: url) }
        let queue = DispatchQueue(label: "test"), analyzer = AudioAnalyzer()
        var playhead: Double?
        let listener = try FileListener(url: url, analyzer: analyzer, queue: queue) { playhead }
        listener.cue(at: 0)
        var hats = 0, previous: Float = 0
        for frame in 0..<240 {
            queue.sync { playhead = frame == 100 ? nil : Double(frame) / 60; listener.advance() }
            let hat = analyzer.snapshot().hat
            if hat > 0.6 && previous <= 0.6 { hats += 1 }
            previous = hat
        }
        // Everything up to the playhead and its lead, exactly as if handed over directly.
        let direct = AudioAnalyzer()
        direct.consume(Array(samples.prefix(Int((239.0 / 60 + FileListener.lead) * 44100))), sampleRate: 44100)
        XCTAssertEqual(analyzer.snapshot().spectrum, direct.snapshot().spectrum)
        XCTAssertEqual(analyzer.snapshot().beatTime, direct.snapshot().beatTime)
        XCTAssertGreaterThanOrEqual(hats, 29, "hats seen at 60 frames a second")

        // A new segment, as after a change of output: the playhead restarts at zero.
        listener.cue(at: 44100)
        queue.sync { playhead = 0.5; listener.advance() }
        direct.consume(Array(samples[44100..<44100 + Int((0.5 + FileListener.lead) * 44100)]), sampleRate: 44100)
        XCTAssertEqual(analyzer.snapshot().spectrum, direct.snapshot().spectrum)
        // Past the end there is nothing more to read.
        queue.sync { playhead = 90; listener.advance(); listener.advance() }
        XCTAssertTrue(analyzer.snapshot().level.isFinite)
    }

    /// The real player, muted. A tap handed over blocks of 100 ms, and the flash
    /// came 70 ms after its kick, and up to a tenth of a second.
    @MainActor func testAPlayingFileIsSeenAsItIsHeard() async throws {
        let url = try write(drums(bpm: 120, kicks: [0, 1, 2, 3], snares: [], hats: [], seconds: 6))
        defer { try? FileManager.default.removeItem(at: url) }
        let controller = AudioController()
        await controller.start(.file, url: url)
        controller.engine?.mainMixerNode.outputVolume = 0
        XCTAssertNil(controller.error)
        var lags = [Double](), previous: Float = 1
        while controller.position < 5, controller.isPlaying {
            let f = controller.analyzer.snapshot(), position = controller.position
            if f.kick > 0.6 && previous <= 0.6 && position > 0.75 {
                let beat = position.truncatingRemainder(dividingBy: 0.5)
                lags.append(beat > 0.35 ? beat - 0.5 : beat)
            }
            previous = f.kick
            try await Task.sleep(nanoseconds: 2_000_000)
        }
        await controller.start(.resting)
        lags.sort()
        XCTAssertGreaterThanOrEqual(lags.count, 7, "kicks seen")
        XCTAssertLessThan(abs(lags[lags.count / 2]), 0.045, "seconds between a kick and its flash")
    }
}
