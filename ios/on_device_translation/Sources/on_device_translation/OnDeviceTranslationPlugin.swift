import Flutter
import UIKit

/// Flutter entry point. Calls arrive on the main thread and are handed to
/// async handlers; results and events are always sent back on the main actor.
public class OnDeviceTranslationPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?
  /// Running streams by id; calling the closure stops the stream.
  var streams: [Int: () -> Void] = [:]
  /// Highest stream id that `startStream` has begun with.
  var maxStartedStreamId = -1
  /// `cancelStream` ids that arrived before their stream was registered.
  var cancelledStreamIds: Set<Int> = []
  /// Bumped when the Dart side (re)starts listening, e.g. after a hot
  /// restart; tasks of an older generation must not touch the new state.
  var streamGeneration = 0

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = OnDeviceTranslationPlugin()
    let channel = FlutterMethodChannel(
      name: "jp.co.mizou/on_device_translation", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: channel)
    let events = FlutterEventChannel(
      name: "jp.co.mizou/on_device_translation/events", binaryMessenger: registrar.messenger())
    events.setStreamHandler(instance)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    Task { @MainActor in
      do {
        guard let value = try await self.route(call.method, args) else {
          result(FlutterMethodNotImplemented)
          return
        }
        result(value is NSNull ? nil : value)
      } catch {
        result(PluginError.wrap(error).flutterError)
      }
    }
  }

  /// Returns `nil` for unknown methods and `NSNull()` for void results.
  @MainActor
  private func route(_ method: String, _ args: [String: Any]) async throws -> Any? {
    switch method {
    // Availability
    case "supportedLanguages":
      return await Availability.supportedLanguages()
    case "languageStatus":
      return await Availability.status(
        source: try args.string("source"), target: try args.string("target"),
        strategy: args.optionalString("strategy")
      ).dartName
    case "languageStatusForText":
      return try await Availability.status(
        forText: try args.string("text"), target: try args.string("target"),
        strategy: args.optionalString("strategy")
      ).dartName
    // Downloads
    case "prepare":
      return try await Downloads.prepare(
        source: try args.string("source"), target: try args.string("target"),
        strategy: args.optionalString("strategy"))
    // Language identification
    case "detectLanguage":
      return try Detection.detect(args)
    // Translation
    case "translate":
      return try await Translator.translate(args)
    case "translateBatch":
      return try await Translator.translateBatch(args)
    case "startStream":
      startStream(try args.int("id"), args)
      return NSNull()
    case "cancelStream":
      cancelStream(try args.int("id"))
      return NSNull()
    default:
      return nil
    }
  }

  // MARK: - Streams

  /// Starts a streamed batch translation; results arrive as `data` events.
  @MainActor
  private func startStream(_ id: Int, _ args: [String: Any]) {
    maxStartedStreamId = max(maxStartedStreamId, id)
    // `cancelStream` overtook this call: finish silently.
    if cancelledStreamIds.remove(id) != nil { return }
    let generation = streamGeneration
    let task = Task { @MainActor in
      do {
        try await Translator.translateStream(args) { response in
          if self.streamGeneration == generation { self.emitData(id, response) }
        }
        if !Task.isCancelled, self.streamGeneration == generation { self.emitDone(id) }
      } catch {
        if !Task.isCancelled, self.streamGeneration == generation { self.emitError(id, error) }
      }
      if self.streamGeneration == generation { self.streams[id] = nil }
    }
    streams[id] = { task.cancel() }
  }

  /// Stops a stream. The Dart side has already closed it, so nothing is sent.
  @MainActor
  private func cancelStream(_ id: Int) {
    if let stop = streams.removeValue(forKey: id) {
      stop()
    } else if id > maxStartedStreamId {
      cancelledStreamIds.insert(id)
    }
  }

  // MARK: - Events

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    eventSink = events
    resetStreams()
    return nil
  }

  /// A new Dart listener (first listen, or after a hot restart whose `_nextId`
  /// starts again from 0): stop everything the old one started and forget
  /// its ids so they cannot collide with the new ones.
  func resetStreams() {
    let stops = Array(streams.values)
    streams = [:]
    maxStartedStreamId = -1
    cancelledStreamIds = []
    streamGeneration += 1
    stops.forEach { $0() }
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  /// Sends `{id, event: "data", data}` to Dart.
  @MainActor
  func emitData(_ id: Int, _ data: [String: Any]) {
    eventSink?(["id": id, "event": "data", "data": data])
  }

  /// Sends `{id, event: "done"}` to Dart; the Dart stream closes.
  @MainActor
  func emitDone(_ id: Int) {
    eventSink?(["id": id, "event": "done"])
  }

  /// Sends `{id, event: "error", code, message, details}`; the Dart stream
  /// fails with the matching typed exception and closes.
  @MainActor
  func emitError(_ id: Int, _ error: Error) {
    let e = PluginError.wrap(error)
    eventSink?([
      "id": id, "event": "error", "code": e.code, "message": e.message,
      "details": e.details.map { $0 as Any } ?? NSNull(),
    ])
  }
}
