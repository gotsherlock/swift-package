# Sherlock

iOS 16+ Swift Package for embedding Sherlock submission forms.

## Installation

In Xcode: **File → Add Package Dependencies…** and enter:

```text
https://github.com/adenalhardan/sherlock-swift-package
```

Or add it to `Package.swift`:

```swift
.package(url: "https://github.com/adenalhardan/sherlock-swift-package.git", from: "0.0.1")
```

## Usage

```swift
import Sherlock
import SwiftUI

struct ContentView: View {
    @State private var showSubmit = false

    var body: some View {
        Button("Submit TikTok") {
            showSubmit = true
        }
        .sherlockSubmitSheet(
            isPresented: $showSubmit,
            formID: "<form-id>",
            userID: "<user-id>",
            onEvent: { event in
                if case .submitted(let url) = event {
                    print(url ?? "")
                }
            }
        ) {
            LinearGradient(
                colors: [.mint.opacity(0.2), .white],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}
```

Pass `submitBehavior: .dismiss` to close the sheet automatically after submission.
