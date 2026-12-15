import SwiftUI

@MainActor
struct SherlockSubmitView<Background: View>: View {
    private enum SubmissionPhase {
        case pending
        case submitted

        var closeButtonTitle: String {
            switch self {
            case .pending:
                return "Close"
            case .submitted:
                return "Done"
            }
        }
    }

    let configuration: SherlockConfiguration
    let onEvent: (@MainActor (SherlockEvent) -> Void)?
    let onError: (@MainActor (SherlockError) -> Void)?
    private let background: Background

    @Environment(\.dismiss) private var dismiss
    @StateObject private var session: SherlockWebViewSession
    @State private var submissionPhase: SubmissionPhase = .pending

    init(
        configuration: SherlockConfiguration,
        onEvent: (@MainActor (SherlockEvent) -> Void)? = nil,
        onError: (@MainActor (SherlockError) -> Void)? = nil,
        @ViewBuilder background: () -> Background
    ) {
        self.configuration = configuration
        self.onEvent = onEvent
        self.onError = onError
        self.background = background()
        self._session = StateObject(wrappedValue: SherlockWebViewSession(configuration: configuration))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                background.ignoresSafeArea()

                switch session.loadState {
                case .loading:
                    SherlockWebView(
                        session: session,
                        onEvent: handleEvent,
                        onError: onError
                    )
                    .ignoresSafeArea(edges: .bottom)

                    ProgressView()
                        .tint(Color(red: 0x60 / 255, green: 0x60 / 255, blue: 0x60 / 255))
                case .loaded:
                    SherlockWebView(
                        session: session,
                        onEvent: handleEvent,
                        onError: onError
                    )
                    .ignoresSafeArea(edges: .bottom)
                case .failed(let error):
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 28, weight: .medium))
                            .foregroundStyle(Color(red: 0x60 / 255, green: 0x60 / 255, blue: 0x60 / 255))
                        Text(error.errorDescription ?? "Something went wrong.")
                            .font(.body)
                            .foregroundStyle(Color(red: 0x18 / 255, green: 0x18 / 255, blue: 0x18 / 255))
                            .multilineTextAlignment(.center)
                        Button("Try Again") {
                            session.load()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0x18 / 255, green: 0x18 / 255, blue: 0x18 / 255))
                    }
                    .padding(.horizontal, 24)
                }
            }
            .ignoresSafeArea(.keyboard)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(submissionPhase.closeButtonTitle) {
                        dismiss()
                    }
                }
            }
            .task {
                session.onEvent = handleEvent
                session.onError = onError
                session.load()
            }
            .onDisappear {
                session.teardown()
                onEvent?(.dismissed)
            }
        }
        .ignoresSafeArea(.keyboard)
    }

    private func handleEvent(_ event: SherlockEvent) {
        if case .submitted = event {
            submissionPhase = .submitted
        }
        onEvent?(event)
        if case .submitted = event, case .dismiss = configuration.submitBehavior {
            dismiss()
        }
    }
}

public extension View {
    func sherlockSubmitSheet(
        isPresented: Binding<Bool>,
        formID: String,
        userID: String,
        returnURL: URL,
        submitBehavior: SherlockSubmitBehavior = .showStatus,
        onEvent: (@MainActor (SherlockEvent) -> Void)? = nil,
        onError: (@MainActor (SherlockError) -> Void)? = nil
    ) -> some View {
        sherlockSubmitSheet(
            isPresented: isPresented,
            formID: formID,
            userID: userID,
            returnURL: returnURL,
            submitBehavior: submitBehavior,
            onEvent: onEvent,
            onError: onError
        ) {
            Color(red: 0xfd / 255, green: 0xfd / 255, blue: 0xfd / 255)
        }
    }

    func sherlockSubmitSheet<Background: View>(
        isPresented: Binding<Bool>,
        formID: String,
        userID: String,
        returnURL: URL,
        submitBehavior: SherlockSubmitBehavior = .showStatus,
        onEvent: (@MainActor (SherlockEvent) -> Void)? = nil,
        onError: (@MainActor (SherlockError) -> Void)? = nil,
        @ViewBuilder background: @escaping () -> Background
    ) -> some View {
        sheet(isPresented: isPresented) {
            SherlockSubmitView(
                configuration: SherlockConfiguration(
                    formID: formID,
                    userID: userID,
                    returnURL: returnURL,
                    submitBehavior: submitBehavior
                ),
                onEvent: onEvent,
                onError: onError,
                background: background
            )
        }
    }
}
