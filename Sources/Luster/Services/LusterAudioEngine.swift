@preconcurrency import AVFoundation
import Foundation

/// Subtle, zero-dependency procedural glass chime synthesizer for Luster scan & clean completions.
final class LusterAudioEngine: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var isStarted = false
    private let sampleRate: Double = 44_100

    func playChime(bright: Bool = true) {
        guard !CommandLine.arguments.contains("--export-screenshots") else { return }
        ensureStarted()
        let freqs: [Double] = bright ? [523.25, 659.25, 783.99, 1046.50] : [440.0, 554.37, 659.25]
        let duration = 0.72
        let frames = AVAudioFrameCount(sampleRate * duration)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let left = buffer.floatChannelData?[0],
              let right = buffer.floatChannelData?[1]
        else { return }

        buffer.frameLength = frames
        for i in 0..<Int(frames) {
            let t = Double(i) / sampleRate
            var sample = 0.0
            for (idx, f) in freqs.enumerated() {
                let onset = Double(idx) * 0.045
                if t >= onset {
                    let localT = t - onset
                    let env = min(1.0, localT / 0.012) * exp(-localT * 5.2)
                    sample += sin(2.0 * .pi * f * localT) * env * (0.11 / Double(idx + 1).squareRoot())
                }
            }
            let out = Float(tanh(sample * 1.1) * 0.6)
            left[i] = out
            right[i] = out
        }

        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        if !player.isPlaying {
            player.play()
        }
    }

    private func ensureStarted() {
        guard !isStarted else { return }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.65
        do {
            try engine.start()
            isStarted = true
        } catch {
            isStarted = false
        }
    }
}
