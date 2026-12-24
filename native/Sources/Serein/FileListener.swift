import AVFoundation
import QuartzCore

/// Gives the analyser a playing file as it is heard.
///
/// A tap on the player looks like the way to do this, but macOS delivers taps
/// in blocks of 100 ms or more whatever size is asked for: the picture trailed
/// the sound by up to a tenth of a second, and of the hits inside a block only
/// the last was ever seen. So the file is opened a second time and read
/// alongside the player, a few milliseconds at a time.
///
/// The file, its place in it and the analyser are touched only on `queue`; the
/// timer only by the owner, on the main thread.
final class FileListener: @unchecked Sendable {
    /// How far ahead of the ear to read. The picture takes about a frame and a
    /// half to reach the screen, and a hit a few milliseconds to be recognised.
    static let lead = 0.025

    private let file: AVAudioFile
    private let analyzer: AudioAnalyzer
    private let queue: DispatchQueue
    /// Seconds since the segment began that are being heard now, or nil when
    /// nothing is playing.
    private let heard: () -> Double?
    private var start: AVAudioFramePosition = 0
    private var read: AVAudioFramePosition = 0
    private var timer: DispatchSourceTimer?

    init(url: URL, analyzer: AudioAnalyzer, queue: DispatchQueue, heard: @escaping () -> Double?) throws {
        file = try AVAudioFile(forReading: url)
        self.analyzer = analyzer; self.queue = queue; self.heard = heard
    }

    deinit { timer?.cancel() }

    /// The player's next segment begins here.
    func cue(at frame: AVAudioFramePosition) {
        queue.async { [self] in start = frame; read = frame }
    }

    func run() {
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(5), leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in self?.advance() }
        timer.resume()
        self.timer = timer
    }

    func rest() { timer?.cancel(); timer = nil }

    /// Read up to the playhead. Called on `queue`.
    func advance() {
        guard let heard = heard() else { return }
        let rate = file.processingFormat.sampleRate
        let target = min(file.length, start + AVAudioFramePosition((heard + Self.lead) * rate))
        // After a long stall, such as the Mac sleeping, listen from here rather
        // than race through everything that was missed.
        if target - read > AVAudioFramePosition(rate) { read = target - 4096 }
        guard target > read,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(target - read)) else { return }
        do {
            if file.framePosition != read { file.framePosition = read }
            try file.read(into: buffer, frameCount: AVAudioFrameCount(target - read))
        } catch { return }
        read += AVAudioFramePosition(buffer.frameLength)
        analyzer.consume(CaptureSink.mono(buffer), sampleRate: rate)
    }
}

extension AVAudioPlayerNode {
    /// Seconds of the current segment heard so far. The render time is when the
    /// latest buffer reaches the output, a little in the future, and wireless
    /// headphones add their own delay after that.
    func heard(after latency: TimeInterval) -> Double? {
        guard let node = lastRenderTime, node.isHostTimeValid,
              let time = playerTime(forNodeTime: node) else { return nil }
        return Double(time.sampleTime) / time.sampleRate
            + CACurrentMediaTime() - AVAudioTime.seconds(forHostTime: node.hostTime) - latency
    }
}
