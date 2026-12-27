// The player behind both voices, what AudioTrack and LoudnessEnhancer are on Android.
import AVFoundation

/// Android's amplifier for `loud`.
let LOUD_DB: Float = 8

@MainActor final class Playback {
    private var engine: AVAudioEngine?
    private var end: Task<Void, Never>?

    /// A new engine for every line, so that route changes and resets leave nothing behind. False: nothing is heard.
    func play(_ pcm: Pcm, volume: Float, boost: Float, _ done: @escaping @MainActor () -> Void) -> Bool {
        stop()
        guard !pcm.samples.isEmpty, pcm.rate > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: Double(pcm.rate), channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(pcm.samples.count)),
              let channel = buffer.floatChannelData?[0] else { return false }
        buffer.frameLength = AVAudioFrameCount(pcm.samples.count)
        pcm.samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: $0.count) }

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        var chain: [AVAudioNode] = [player]
        if boost > 0 {
            let amplifier = AVAudioUnitEQ(numberOfBands: 1)
            amplifier.globalGain = boost
            // Else the peaks of the amplified voice clip.
            let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
                componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
                componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
            chain += [amplifier, limiter]
        }
        for node in chain { engine.attach(node) }
        let after: [AVAudioNode] = Array(chain.dropFirst()) + [engine.mainMixerNode]
        for (from, to) in zip(chain, after) { engine.connect(from, to: to, format: format) }
        engine.mainMixerNode.outputVolume = volume
        do { try engine.start() } catch { return false }
        player.scheduleBuffer(buffer, completionHandler: nil)
        player.play()
        self.engine = engine
        let seconds = Double(pcm.samples.count) / Double(pcm.rate) + 0.3
        end = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if Task.isCancelled { return }
            // Stopped before `done`, which gives the audio session back.
            self.stop()
            done()
        }
        return true
    }

    func stop() {
        end?.cancel()
        end = nil
        engine?.stop()
        engine = nil
    }
}
