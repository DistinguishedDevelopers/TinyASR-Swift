# TinyASR

Swift wrapper around [tinyasr](https://github.com/dkaraush/tinyasr): small (~35 MB), fast, fully on-device speech
recognition for 75 languages, with live streaming and paragraph breaks.

**License: GPL-3.0-or-later** (inherited from tinyasr and its models). Apps that distribute this package must be
GPL-compatible.

## Installation

Swift Package Manager (macOS 14+):

```swift
.package(url: "https://github.com/DistinguishedDevelopers/TinyASR-Swift.git", from: "1.0.0")
// target dependency:
.product(name: "TinyASR", package: "TinyASR-Swift")
```

In Xcode: File → Add Package Dependencies… and paste the repository URL.

## Usage

```swift
import TinyASR

let engine = TinyASREngine(modelsDirectory: URL.applicationSupportDirectory.appending(path: "MyApp/TinyASR"))
try await engine.load(.enRuUk, paragraphs: true)          // downloads the model on first use

// Whole recording (16 kHz mono Float samples)
let text = try await engine.transcribe(samples: samples, languages: "en,ru")

// Live: convert mic buffers with StreamingResampler, push, read the text so far
let resampler = StreamingResampler()
try await engine.beginStream(languages: "en,ru")
if let soFar = await engine.push(resampler.convert(micBuffer)) { print(soFar) }
let final = await engine.finishStream()
```

Restrict `languages` (e.g. `"en,ru"`) when a bundle contains similar languages; otherwise Russian and Ukrainian can be mixed.

## Building the binary

The C library ships as a prebuilt universal XCFramework attached to each GitHub release (`CTinyASR.xcframework.zip`);
`Package.swift` downloads it by URL and checksum. To build it yourself (Rust required) and develop against it:

```sh
scripts/build-xcframework.sh
TINYASR_LOCAL_BINARY=1 swift test
```
