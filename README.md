# Sherlock

iOS 16+ Swift Package for embedding Sherlock submission forms.

## Installation

In Xcode: **File → Add Package Dependencies…** and enter:

```text
https://github.com/gotsherlock/swift-package
```

Or add it to `Package.swift`:

```swift
.package(url: "https://github.com/gotsherlock/swift-package.git", from: "0.0.10")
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
            returnURL: URL(string: "myapp://sherlock")!,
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

Pass a custom URL scheme registered in your app’s `Info.plist` or a Universal Link as `returnURL` so users are redirected back to your app after logging in with TikTok.

Pass `submitBehavior: .dismiss` to close the sheet automatically after submission.
