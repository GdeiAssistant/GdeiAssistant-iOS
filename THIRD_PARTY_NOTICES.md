# Third-Party Notices

This repository (`GdeiAssistant-iOS`) is licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).

## Application Runtime Dependencies

`GdeiAssistant-iOS` currently has **no third-party Swift Package Manager, CocoaPods, or Carthage runtime dependencies**. The iOS application and test targets link solely against Apple system frameworks provided by the Xcode / iOS SDK (such as SwiftUI, Foundation, Security, Combine, and UIKit).

## Display Font

Titles use a subset of **Noto Serif SC Black**, distributed under the SIL Open Font License 1.1. The licence ships with the app: [NOTO-SERIF-OFL.txt](GdeiAssistant-iOS/Resources/NOTO-SERIF-OFL.txt).

## Place Names

Translated place names are adapted from **GeoNames** (`https://www.geonames.org/`) under the [Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/) licence. See [`docs/location-names.md`](docs/location-names.md).

## Schedule Catalogue and Adapters

`ShiGuangSchedule/shiguang_warehouse` is distributed under the MIT License. The app downloads the catalogue and selected adapters on demand at the revision specified by the bundled pin. See [On-device schedule import](docs/schedule-import.md).

```text
MIT License

Copyright (c) 2025 星河欲转

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## CI / Development Tooling

The repository's GitHub Actions workflows reference third-party actions (for example `actions/checkout`, `actions/upload-artifact`, `github/codeql-action`, `gitleaks/gitleaks-action`, and `rhysd/actionlint`) solely during CI execution. Those actions are governed by their respective upstream licenses and are not bundled into the compiled iOS application.

## Updating This File

If any third-party Swift package, binary framework, or vendored source component is added to the iOS app or test targets in the future, record its component name, version, license, and required attribution notice in this file.
