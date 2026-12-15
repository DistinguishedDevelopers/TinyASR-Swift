import Foundation

public enum TinyASRError: Error, LocalizedError, Sendable {
    case modelNotLoaded
    case recordingEmpty
    case noSpeech
    case downloadFailed(String)
    case invalidModelFile(String)
    case loadFailed(String)
    case sessionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .modelNotLoaded: "TinyASR model is not loaded."
        case .recordingEmpty: "No audio was provided."
        case .noSpeech: "TinyASR detected no speech in the audio."
        case .downloadFailed(let m): "TinyASR model download failed: \(m)"
        case .invalidModelFile(let m): "TinyASR model file is invalid: \(m)"
        case .loadFailed(let m): "TinyASR failed to load model: \(m)"
        case .sessionFailed(let m): "TinyASR session failed: \(m)"
        }
    }
}
