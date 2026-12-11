import SwiftUI
import Translation
import UIKit

/// Runs work with a `TranslationSession` obtained from SwiftUI's
/// `.translationTask`, which is the only way to get a session that may show
/// the system's language download sheet.
///
/// A 1×1 pt, transparent, non-interactive `UIHostingController` is added as a
/// child of the app's top-most view controller for the duration of the work
/// and removed afterwards. Removing it cancels the SwiftUI task, so
/// `cancel()` also stops a running translation.
@MainActor
final class HostedSession {
  private var host: UIHostingController<HostView>?
  private var continuation: CheckedContinuation<Any, Error>?

  /// Returns what `body` returns. Throws `presentationUnavailable` when the
  /// app has no visible window.
  func run(
    _ configuration: TranslationSession.Configuration,
    _ body: @escaping @MainActor (TranslationSession) async throws -> Any
  ) async throws -> Any {
    guard let parent = UIApplication.shared.topViewController else {
      throw PluginError.presentationUnavailable()
    }
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Any, Error>) in
        self.continuation = cont
        let view = HostView(configuration: configuration) { [weak self] session in
          do {
            let value = try await body(session)
            self?.finish(.success(value))
          } catch {
            self?.finish(.failure(error))
          }
        }
        let host = UIHostingController(rootView: view)
        host.view.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
        host.view.backgroundColor = .clear
        host.view.isUserInteractionEnabled = false
        host.view.accessibilityElementsHidden = true
        parent.addChild(host)
        parent.view.addSubview(host.view)
        host.didMove(toParent: parent)
        self.host = host
      }
    } onCancel: {
      Task { @MainActor in self.cancel() }
    }
  }

  /// Stops the work; `run` throws `CancellationError`.
  func cancel() {
    finish(.failure(CancellationError()))
  }

  private func finish(_ result: Result<Any, Error>) {
    if let host {
      host.willMove(toParent: nil)
      host.view.removeFromSuperview()
      host.removeFromParent()
      self.host = nil
    }
    guard let cont = continuation else { return }
    continuation = nil
    cont.resume(with: result)
  }
}

struct HostView: View {
  let configuration: TranslationSession.Configuration
  let action: @MainActor (TranslationSession) async -> Void

  var body: some View {
    Color.clear.translationTask(configuration) { session in
      await action(session)
    }
  }
}

extension UIApplication {
  /// The top-most presented view controller of the foreground key window.
  var topViewController: UIViewController? {
    let scenes = connectedScenes.compactMap { $0 as? UIWindowScene }
      .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
    let windows = scenes.flatMap(\.windows)
    guard let window = windows.first(where: \.isKeyWindow) ?? windows.first(where: { !$0.isHidden })
    else { return nil }
    var vc = window.rootViewController
    while let presented = vc?.presentedViewController, !presented.isBeingDismissed {
      vc = presented
    }
    return vc
  }
}
