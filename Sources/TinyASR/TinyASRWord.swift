import Foundation

/// A recognized word with timing.
public struct TinyASRWord: Sendable, Equatable {
    /// The word including its punctuation. Paragraph breaks are words with the text "\n" or "\n\n".
    public let text: String
    /// Seconds from the start of the audio.
    public let start: Double
    public let end: Double
    /// True when the word is written without a space before it (Chinese characters, Khmer syllables,
    /// paragraph breaks and the first word after one).
    public let join: Bool

    public init(text: String, start: Double = 0, end: Double = 0, join: Bool = false) {
        self.text = text
        self.start = start
        self.end = end
        self.join = join
    }

    /// Joins words into display text, honouring `join`.
    public static func render(_ words: [TinyASRWord]) -> String {
        var out = ""
        for word in words {
            if !out.isEmpty && !word.join { out += " " }
            out += word.text
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Parses the library's JSON word array (`[{"text","start","end","join"?}]`).
    static func parse(_ value: Any?) -> [TinyASRWord] {
        guard let array = value as? [[String: Any]] else { return [] }
        return array.compactMap { dict in
            guard let text = dict["text"] as? String else { return nil }
            return TinyASRWord(
                text: text,
                start: (dict["start"] as? NSNumber)?.doubleValue ?? 0,
                end: (dict["end"] as? NSNumber)?.doubleValue ?? 0,
                join: dict["join"] as? Bool ?? false
            )
        }
    }
}
