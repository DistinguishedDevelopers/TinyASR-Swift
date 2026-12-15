import Foundation

/// Model bundles published in https://github.com/dkaraush/tinyasr/tree/main/models.
/// Each bundle covers several languages (e.g. `enRuUk` = English + Russian + Ukrainian).
public enum TinyASRModel: String, CaseIterable, Sendable, Identifiable {
    case enRuUk = "en-ru-uk"
    case enEsItPt = "en-es-it-pt"
    case frDe = "fr-de"
    case plCsSk = "pl-cs-sk"
    case hiMrUr = "hi-mr-ur"
    case zh
    case ja
    case ko

    public var id: String { rawValue }

    /// Human readable list of the languages the bundle recognizes.
    public var displayName: String {
        switch self {
        case .enRuUk: "English, Russian, Ukrainian"
        case .enEsItPt: "English, Spanish, Italian, Portuguese"
        case .frDe: "French, German"
        case .plCsSk: "Polish, Czech, Slovak"
        case .hiMrUr: "Hindi, Marathi, Urdu"
        case .zh: "Chinese"
        case .ja: "Japanese"
        case .ko: "Korean"
        }
    }

    /// Any other bundle from the repository's `models/` folder can be used by its file name (without `.tzf.gz`)
    /// through `TinyASREngine.load(modelNamed:paragraphs:)`.
    public static let `default`: TinyASRModel = .enRuUk
}
