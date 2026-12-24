import AppKit
import SwiftUI
import WebKit

struct SkylightWebSignInView: View {
    let signIn: SkylightWebSignIn
    let finish: (Result<String, SkylightOAuthError>) -> Void
    let cancel: () -> Void
    @State private var problem: String?
    @State private var attempt = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sign In on Skylight’s Page")
                .font(.headline)
            Text("This page comes from \(SkylightWebSignIn.pageHost). Skylight Bridge saves the session, not your password or code. Syncing waits until you finish or cancel.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            SkylightSignInWebView(signIn: signIn, finish: finish) { problem = $0 }
                .id(attempt)
                .clipShape(.rect(cornerRadius: 8))

            HStack {
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                    Button("Start Over") {
                        self.problem = nil
                        attempt += 1
                    }
                }
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding()
        .frame(width: 480, height: 680)
        .onDisappear(perform: cancel)
    }
}

private struct SkylightSignInWebView: NSViewRepresentable {
    let signIn: SkylightWebSignIn
    let finish: (Result<String, SkylightOAuthError>) -> Void
    let report: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(signIn: signIn, finish: finish, report: report)
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: signIn.authorizeURL))
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        private let signIn: SkylightWebSignIn
        private let finish: (Result<String, SkylightOAuthError>) -> Void
        private let report: (String) -> Void

        init(
            signIn: SkylightWebSignIn,
            finish: @escaping (Result<String, SkylightOAuthError>) -> Void,
            report: @escaping (String) -> Void
        ) {
            self.signIn = signIn
            self.finish = finish
            self.report = report
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            let url = navigationAction.request.url
            guard let frame = navigationAction.targetFrame else {
                // Links such as the terms of service ask for a new window.
                if let url, url.scheme == "https", navigationAction.navigationType == .linkActivated {
                    NSWorkspace.shared.open(url)
                }
                return .cancel
            }
            switch signIn.decision(for: url, isMainFrame: frame.isMainFrame) {
            case .allow:
                return .allow
            case .block:
                report("Skylight tried to open a page outside its sign-in, so it was blocked.")
            case let .finish(code):
                finish(.success(code))
            case .fail:
                finish(.failure(.webSignInFailed))
            }
            return .cancel
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: any Error
        ) {
            show(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            show(error)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            report("Skylight’s page stopped responding.")
        }

        private func show(_ error: any Error) {
            let error = error as NSError
            // A navigation this delegate cancelled is not a page failure.
            if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled { return }
            if error.domain == "WebKitErrorDomain", error.code == 102 { return }
            report(error.localizedDescription)
        }
    }
}
