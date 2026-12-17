@preconcurrency import AVFoundation
import Foundation

/// Subtle, zero-dependency procedural glass chime synthesizer for Luster scan & clean completions.
/// Automatically powers down `AVAudioEngine` when idle so `coreaudiod` sleeps, and recovers cleanly
/// across audio output device changes (e.g., AirPods or external displays).
public final class LusterAudioEngine: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.atelierastra.luster.audio", qos: .utility)
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var isAttached = false
    private var isStarted = false
    private var idleStopWorkItem: DispatchWorkItem?
    private var configObserver: NSObjectProtocol?
    private let sampleRate: Double = 44_100

    public init() {
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            self.queue.async {
                self.isStarted = false
                if self.player.isPlaying {
                    self.player.stop()
                }
            }
        }
    }

    deinit {
        if let observer = configObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        idleStopWorkItem?.cancel()
        if engine.isRunning {
            player.stop()
            engine.stop()
        }
    }

    public func playChime(bright: Bool = true) {
        guard !CommandLine.arguments.contains("--export-screenshots") else { return }
        queue.async { [weak self] in
            self?.playChimeOnQueue(bright: bright)
        }
    }

    private func playChimeOnQueue(bright: Bool) {
        idleStopWorkItem?.cancel()
        guard ensureStartedOnQueue() else { return }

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

        // Release audio hardware once the chime finishes so coreaudiod and Bluetooth sleep cleanly.
        let stopWork = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.player.isPlaying {
                self.player.stop()
            }
            if self.engine.isRunning {
                self.engine.stop()
            }
            self.isStarted = false
        }
        idleStopWorkItem = stopWork
        queue.asyncAfter(deadline: .now() + duration + 0.6, execute: stopWork)
    }

    private func ensureStartedOnQueue() -> Bool {
        if isStarted && engine.isRunning {
            return true
        }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            return false
        }
        if !isAttached {
            engine.attach(player)
            isAttached = true
        }
        engine.disconnectNodeOutput(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.65
        do {
            try engine.start()
            isStarted = true
            return true
        } catch {
            isStarted = false
            return false
        }
    }
}
