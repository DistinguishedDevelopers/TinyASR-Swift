import Testing
import Foundation
@testable import TinyASR

@Suite struct TinyASRWordTests {
    @Test func rendersWithSpacesAndHonoursJoin() {
        let words = [
            TinyASRWord(text: "Hello,"),
            TinyASRWord(text: "world."),
            TinyASRWord(text: "\n\n", join: true),
            TinyASRWord(text: "New", join: true),
            TinyASRWord(text: "paragraph."),
        ]
        #expect(TinyASRWord.render(words) == "Hello, world.\n\nNew paragraph.")
    }

    @Test func rendersUnspacedScripts() {
        let words = ["你", "好"].enumerated().map { TinyASRWord(text: $1, join: $0 > 0) }
        #expect(TinyASRWord.render(words) == "你好")
    }

    @Test func parsesLibraryJSON() throws {
        let json = #"[{"text":"Hi","start":0.5,"end":0.9},{"text":"\n","start":1.0,"end":1.0,"join":true}]"#
        let parsed = TinyASRWord.parse(try JSONSerialization.jsonObject(with: Data(json.utf8)))
        #expect(parsed == [
            TinyASRWord(text: "Hi", start: 0.5, end: 0.9, join: false),
            TinyASRWord(text: "\n", start: 1.0, end: 1.0, join: true),
        ])
    }

    @Test func gunzipRejectsNonGzip() {
        #expect(throws: TinyASRError.self) { try Gzip.decompress(Data(repeating: 0, count: 64)) }
    }

    @Test func gunzipRoundTrip() throws {
        // `printf 'hello tinyasr' | gzip -n | base64`
        let gz = Data(base64Encoded: "H4sIAAAAAAAAA8tIzcnJVyjJzKtMLC4CACmPKfQNAAAA")!
        #expect(String(decoding: try Gzip.decompress(gz), as: UTF8.self) == "hello tinyasr")
    }
}
