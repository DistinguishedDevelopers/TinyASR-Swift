import Foundation
import CTinyASR

/// On-device speech recognition with https://github.com/dkaraush/tinyasr (GPL-3.0-or-later).
///
/// ```swift
/// let engine = TinyASREngine(modelsDirectory: someDirectory)
/// try await engine.load(.enRuUk, paragraphs: true)       // downloads ~35 MB on first use
///
/// // Whole recording (16 kHz mono Float samples):
/// let text = try await engine.transcribe(samples: samples, languages: "en,ru")
///
/// // Live:
/// try await engine.beginStream(languages: "en,ru")
/// if let textSoFar = await engine.push(chunk) { show(textSoFar) }
/// let final = await engine.finishStream()
/// ```
///
/// The C handles are not thread-safe and not `Sendable`; they are only touched from inside this actor.
public actor TinyASREngine {
    /// Where model files are downloaded to (uncompressed) and loaded from.
    public let modelsDirectory: URL
    /// Where models are downloaded from: `<base>/<name>.gz`.
    public let remoteBase: URL

    private nonisolated(unsafe) var models: OpaquePointer?
    private nonisolated(unsafe) var session: OpaquePointer?
    private var loadedModelName: String?
    private var paragraphsLoaded = false

    private var committed: [TinyASRWord] = []
    private var partial: [TinyASRWord] = []

    public static let defaultRemoteBase = URL(string: "https://github.com/dkaraush/tinyasr/raw/main/models/")!

    public init(modelsDirectory: URL, remoteBase: URL = TinyASREngine.defaultRemoteBase) {
        self.modelsDirectory = modelsDirectory
        self.remoteBase = remoteBase
    }

    deinit {
        if let session { tinyasr_session_free(session) }
        if let models { tinyasr_free(models) }
    }

    public var isLoaded: Bool { models != nil }
    public var isStreaming: Bool { session != nil }

    // MARK: - Loading

    /// Loads a model bundle, downloading it first if it is not in `modelsDirectory` yet.
    /// - Parameter paragraphs: also load the paragraph / line-break model; long text then gets "\n\n" breaks.
    public func load(_ model: TinyASRModel, paragraphs: Bool = true) async throws {
        try await load(modelNamed: model.rawValue, paragraphs: paragraphs)
    }

    /// Like `load(_:paragraphs:)` for any bundle in the repository's `models/` folder, by file name
    /// without the `.tzf.gz` suffix (e.g. "tr-az").
    public func load(modelNamed name: String, paragraphs: Bool = true) async throws {
        // The paragraph model can only change while no session or file is running.
        cancelStream()

        if loadedModelName != name || models == nil {
            try await loadRecognizer(named: name)
        }
        try await configureParagraphs(paragraphs)
    }

    private func loadRecognizer(named name: String) async throws {
        if let old = models {
            tinyasr_free(old)
            models = nil
            loadedModelName = nil
            paragraphsLoaded = false
        }

        try FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
        let asrURL = try await ensureFile(named: "\(name).tzf")
        let vadURL = try await ensureFile(named: "silero_vad.onnx")

        let asrData = try Data(contentsOf: asrURL, options: .mappedIfSafe)
        let vadData = try Data(contentsOf: vadURL, options: .mappedIfSafe)

        var errBuf = [CChar](repeating: 0, count: 512)
        let loaded: OpaquePointer? = asrData.withUnsafeBytes { asr in
            vadData.withUnsafeBytes { vad in
                tinyasr_load(
                    asr.bindMemory(to: UInt8.self).baseAddress, asr.count,
                    vad.bindMemory(to: UInt8.self).baseAddress, vad.count,
                    &errBuf, errBuf.count
                )
            }
        }

        guard let loaded else {
            // A corrupt download would fail forever otherwise; drop it so the next attempt re-downloads.
            try? FileManager.default.removeItem(at: asrURL)
            throw TinyASRError.loadFailed(errBuf.withUnsafeBufferPointer { String(cString: $0.baseAddress!) })
        }

        tinyasr_set_threads(loaded, UInt32(max(1, min(4, ProcessInfo.processInfo.activeProcessorCount / 2))))
        models = loaded
        loadedModelName = name
    }

    /// Loads (or unloads) the optional paragraph / line-break model.
    private func configureParagraphs(_ enabled: Bool) async throws {
        guard let models, paragraphsLoaded != enabled else { return }

        if !enabled {
            _ = tinyasr_set_para(models, nil, 0, nil, 0)
            paragraphsLoaded = false
            return
        }

        let url = try await ensureFile(named: "tinypar.tpar")
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        var errBuf = [CChar](repeating: 0, count: 256)
        let ok = data.withUnsafeBytes {
            tinyasr_set_para(models, $0.bindMemory(to: UInt8.self).baseAddress, $0.count, &errBuf, errBuf.count)
        }
        if ok == 1 {
            paragraphsLoaded = true
        } else {
            // Paragraphs are a nicety; never fail recognition over them.
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Returns the path of an uncompressed model file, downloading and gunzipping it on first use.
    private func ensureFile(named name: String) async throws -> URL {
        let target = modelsDirectory.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: target.path) { return target }

        let remote = remoteBase.appendingPathComponent("\(name).gz")
        let (tmp, response) = try await URLSession.shared.download(from: remote)
        defer { try? FileManager.default.removeItem(at: tmp) }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw TinyASRError.downloadFailed("HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0) for \(remote.absoluteString)")
        }

        let raw = try Gzip.decompress(try Data(contentsOf: tmp, options: .mappedIfSafe))
        // Write atomically so an interrupted run never leaves a truncated model behind.
        try raw.write(to: target, options: .atomic)
        return target
    }

    // MARK: - Whole-recording transcription

    /// Transcribes 16 kHz mono Float samples in [-1, 1] with the full-context pass.
    /// - Parameter languages: comma-separated codes to restrict recognition to ("en,ru"); nil = every language
    ///   of the loaded bundle (the surest result wins; that many times the cost).
    public func transcribe(samples: [Float], languages: String? = nil) throws -> String {
        let text = TinyASRWord.render(try transcribeWords(samples: samples, languages: languages))
        guard !text.isEmpty else { throw TinyASRError.noSpeech }
        return text
    }

    /// Like `transcribe(samples:languages:)` but returns the words with timestamps.
    public func transcribeWords(samples: [Float], languages: String? = nil) throws -> [TinyASRWord] {
        guard let models else { throw TinyASRError.modelNotLoaded }
        guard !samples.isEmpty else { throw TinyASRError.recordingEmpty }

        // beam 0 = library default (4).
        let file = samples.withUnsafeBufferPointer { tinyasr_file_new(models, $0.baseAddress, $0.count, languages, 0) }
        guard let file else { throw TinyASRError.sessionFailed("could not start transcription") }
        defer { tinyasr_file_free(file) }

        var words: [TinyASRWord] = []
        while let json = tinyasr_file_next(file) {
            let data = Data(String(cString: json).utf8)
            words.append(contentsOf: TinyASRWord.parse(try? JSONSerialization.jsonObject(with: data)))
        }
        return words
    }

    // MARK: - Streaming

    /// Starts a live session (replacing any running one). Then feed audio with `push(_:)`.
    public func beginStream(languages: String? = nil) throws {
        guard let models else { throw TinyASRError.modelNotLoaded }
        cancelStream()
        // start_lang nil: the first. clock nil. beam 0: default. low_cpu 0.
        guard let new = tinyasr_session_new(models, languages, nil, nil, 0, 0) else {
            throw TinyASRError.sessionFailed("could not start a streaming session")
        }
        session = new
        committed = []
        partial = []
    }

    /// Feeds 16 kHz mono samples. Returns the text so far (final + not-yet-final words) when it changed,
    /// nil when nothing changed.
    public func push(_ samples: [Float]) -> String? {
        guard let session, !samples.isEmpty else { return nil }
        let json = samples.withUnsafeBufferPointer { tinyasr_session_push(session, $0.baseAddress, $0.count) }
        guard handleEvents(json) else { return nil }
        return TinyASRWord.render(committed + partial)
    }

    /// Words that will not change any more.
    public var committedWords: [TinyASRWord] { committed }

    /// Ends the session and returns the final text. With the paragraph model loaded, the committed words are
    /// replaced with full-context paragraphs at this point.
    public func finishStream() -> String {
        guard let session else { return "" }
        _ = handleEvents(tinyasr_session_finish(session))
        let text = TinyASRWord.render(committed.isEmpty ? partial : committed)
        cancelStream()
        return text
    }

    /// Drops the live session, if any, without producing text.
    public func cancelStream() {
        if let session { tinyasr_session_free(session) }
        session = nil
        committed = []
        partial = []
    }

    /// Applies a JSON event array from push/finish. Returns true if the visible text may have changed.
    private func handleEvents(_ json: UnsafePointer<CChar>?) -> Bool {
        guard let json,
              let events = try? JSONSerialization.jsonObject(with: Data(String(cString: json).utf8)) as? [[String: Any]]
        else { return false }

        var changed = false
        for event in events {
            switch event["type"] as? String {
            case "commit":
                committed.append(contentsOf: TinyASRWord.parse(event["words"]))
                partial = [] // a following "partial" event carries what is still open
                changed = true
            case "replace":
                committed = TinyASRWord.parse(event["words"])
                partial = []
                changed = true
            case "partial":
                partial = TinyASRWord.parse(event["open"]) + TinyASRWord.parse(event["tail"])
                changed = true
            default:
                break // "language" / "eou" are not needed here
            }
        }
        return changed
    }
}
