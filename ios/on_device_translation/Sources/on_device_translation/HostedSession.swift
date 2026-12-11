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
///
/// Hosted sessions run one at a time (the system can show only one download
/// sheet), in call order. If the `.translationTask` action has not started
/// within `startTimeout` — or the host view disappears before it starts — the
/// call throws `presentationUnavailable` instead of waiting forever. Once the
/// action has started (the user may be looking at the download sheet), there
/// is no time limit.
@MainActor
final class HostedSession {
  /// How long to wait for SwiftUI to start the `.translationTask` action.
  static var startTimeout: Duration = .seconds(10)

  private static let queue = SerialGate()

  private var host: UIHostingController<HostView>?
  private var continuation: CheckedContinuation<Any, Error>?
  private var started = false
  private var watchdog: Task<Void, Never>?

  /// Returns what `body` returns. Throws `presentationUnavailable` when the
  /// app has no visible window or the session never starts.
  func run(
    _ configuration: TranslationSession.Configuration,
    _ body: @escaping @MainActor (TranslationSession) async throws -> Any
  ) async throws -> Any {
    try await Self.queue.acquire()
    defer { Self.queue.release() }
    try Task.checkCancellation()
    guard let parent = UIApplication.shared.topViewController else {
      throw PluginError.presentationUnavailable()
    }
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Any, Error>) in
        self.continuation = cont
        let view = HostView(
          configuration: configuration,
          action: { [weak self] session in
            guard let self, self.continuation != nil else { return }
            self.started = true
            self.watchdog?.cancel()
            self.watchdog = nil
            do {
              let value = try await body(session)
              self.finish(.success(value))
            } catch {
              self.finish(.failure(error))
            }
          },
          onDisappear: { [weak self] in self?.hostDisappeared() })
        let host = UIHostingController(rootView: view)
        host.view.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
        host.view.backgroundColor = .clear
        host.view.isUserInteractionEnabled = false
        host.view.accessibilityElementsHidden = true
        parent.addChild(host)
        parent.view.addSubview(host.view)
        host.didMove(toParent: parent)
        self.host = host
        let timeout = Self.startTimeout
        self.watchdog = Task { @MainActor [weak self] in
          try? await Task.sleep(for: timeout)
          guard !Task.isCancelled, let self, !self.started else { return }
          self.finish(.failure(PluginError.presentationUnavailable()))
        }
      }
    } onCancel: {
      Task { @MainActor in self.cancel() }
    }
  }

  /// Stops the work; `run` throws `CancellationError`.
  func cancel() {
    finish(.failure(CancellationError()))
  }

  /// The host left the hierarchy before SwiftUI started the action, so it
  /// never will.
  private func hostDisappeared() {
    guard !started else { return }
    finish(.failure(PluginError.presentationUnavailable()))
  }

  private func finish(_ result: Result<Any, Error>) {
    watchdog?.cancel()
    watchdog = nil
    let host = self.host
    self.host = nil
    let cont = continuation
    continuation = nil
    if let host {
      host.willMove(toParent: nil)
      host.view.removeFromSuperview()
      host.removeFromParent()
    }
    cont?.resume(with: result)
  }
}

/// A first-in, first-out lock for the main actor. Waiting is cancellable.
@MainActor
final class SerialGate {
  private var busy = false
  private var waiters: [(id: UUID, cont: CheckedContinuation<Void, Error>)] = []

  func acquire() async throws {
    if !busy {
      busy = true
      return
    }
    let id = UUID()
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
        if Task.isCancelled {
          cont.resume(throwing: CancellationError())
        } else {
          waiters.append((id, cont))
        }
      }
    } onCancel: {
      Task { @MainActor in self.dropWaiter(id) }
    }
  }

  /// Hands the lock to the next waiter, or frees it.
  func release() {
    if waiters.isEmpty {
      busy = false
    } else {
      waiters.removeFirst().cont.resume()
    }
  }

  private func dropWaiter(_ id: UUID) {
    guard let i = waiters.firstIndex(where: { $0.id == id }) else { return }
    waiters.remove(at: i).cont.resume(throwing: CancellationError())
  }
}

struct HostView: View {
  let configuration: TranslationSession.Configuration
  let action: @MainActor (TranslationSession) async -> Void
  let onDisappear: @MainActor () -> Void

  var body: some View {
    Color.clear
      .translationTask(configuration) { session in
        await action(session)
      }
      .onDisappear(perform: onDisappear)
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
