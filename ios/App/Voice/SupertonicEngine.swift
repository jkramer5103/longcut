// The sherpa-onnx part of voice/Supertonic.kt. Only for the worker queue of `Supertonic`.
import Foundation
import SherpaOnnx

private let STEPS = 5
private let THREADS = 2

final class SupertonicEngine: @unchecked Sendable {
    private var tts: SherpaOnnxOfflineTtsWrapper?

    /// Loads the model at the first line. Nil if nothing came of it.
    func synthesize(_ dir: URL, _ text: String, language: String, speaker: Int) -> Pcm? {
        guard let tts = tts ?? load(dir) else { return nil }
        self.tts = tts
        let config = SherpaOnnxGenerationConfigSwift(speed: 1, sid: speaker, numSteps: STEPS, extra: ["lang": language])
        let audio = tts.generateWithConfig(text: text, config: config, callback: nil, arg: nil)
        let samples = audio.samples
        return samples.isEmpty ? nil : Pcm(samples: samples, rate: Int(audio.sampleRate))
    }

    private func load(_ dir: URL) -> SherpaOnnxOfflineTtsWrapper? {
        let paths = ["duration_predictor.int8.onnx", "text_encoder.int8.onnx", "vector_estimator.int8.onnx", "vocoder.int8.onnx",
                     "tts.json", "unicode_indexer.bin", "voice.bin"].map { dir.appendingPathComponent($0).path }
        // With a file missing the native library ends the app instead of failing.
        guard paths.allSatisfy({ FileManager.default.fileExists(atPath: $0) }) else { return nil }
        // The C config only points into these strings.
        return withExtendedLifetime(paths) {
            let model = sherpaOnnxOfflineTtsSupertonicModelConfig(
                durationPredictor: paths[0], textEncoder: paths[1], vectorEstimator: paths[2], vocoder: paths[3],
                ttsJson: paths[4], unicodeIndexer: paths[5], voiceStyle: paths[6])
            var config = sherpaOnnxOfflineTtsConfig(model: sherpaOnnxOfflineTtsModelConfig(numThreads: THREADS, supertonic: model))
            let wrapper = SherpaOnnxOfflineTtsWrapper(config: &config)
            return wrapper.tts == nil ? nil : wrapper
        }
    }

    func release() { tts = nil }
}
