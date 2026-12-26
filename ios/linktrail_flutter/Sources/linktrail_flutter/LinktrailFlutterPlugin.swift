import Flutter
import LinkTrailSDK
import SwiftUI
import UIKit

/// Flutter plugin wrapping the native `LinkTrailSDK` iOS SDK.
public class LinktrailFlutterPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  // Links and attribution go through buffers so nothing native delivers before (or between) Dart
  // listeners is lost. The native onLink/onAttribution callbacks are registered only once Dart first
  // listens: native keeps an unclaimed deferred link persisted until then.
  fileprivate let linkRelay = EventRelay<[String: Any?]>()
  fileprivate let attributionRelay = EventRelay<[String: Any?]>(keepLastOnly: true)
  fileprivate var linkHookWanted = false
  fileprivate var attributionHookWanted = false
  private var autoHandleLinks = true
  fileprivate var onErrorSink: FlutterEventSink?

  /// On a cold launch the open-URL / Universal-Link callbacks can fire before Dart has called
  /// configure(), so LinkTrail.shared is still nil and the link would be lost. Buffer it here and
  /// replay it once configure() runs.
  private var pendingLaunchURL: URL?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = LinktrailFlutterPlugin()

    let channel = FlutterMethodChannel(name: "linktrail_flutter", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: channel)

    FlutterEventChannel(name: "linktrail_flutter/onLink", binaryMessenger: registrar.messenger())
      .setStreamHandler(LinkStreamHandler(plugin: instance))
    FlutterEventChannel(name: "linktrail_flutter/onAttribution", binaryMessenger: registrar.messenger())
      .setStreamHandler(AttributionStreamHandler(plugin: instance))
    FlutterEventChannel(name: "linktrail_flutter/onError", binaryMessenger: registrar.messenger())
      .setStreamHandler(ErrorStreamHandler(plugin: instance))

    // Auto-capture Universal Links / custom-scheme opens without any AppDelegate boilerplate.
    // Apps on the classic UIApplicationDelegate lifecycle deliver these to addApplicationDelegate;
    // apps on the iOS 13+ UIScene lifecycle (the default in recent Flutter templates, required on
    // iOS 26) deliver them to addSceneDelegate instead. Register for both so links are captured
    // regardless of which lifecycle the host app uses.
    registrar.addApplicationDelegate(instance)
    registrar.addSceneDelegate(instance)

    // Native paste button (UIPasteControl) for deferred-attribution click tokens (iOS 16+).
    registrar.register(
      LinkTrailPasteButtonFactory(messenger: registrar.messenger()),
      withId: "linktrail_flutter/paste_button")
  }

  /// (Re)registers the native callback hooks on the current `LinkTrail.shared` instance.
  fileprivate func attachHooks() {
    guard let sdk = LinkTrail.shared else { return }
    if linkHookWanted {
      sdk.onLink { [weak self] link, source in
        self?.linkRelay.send(["link": link.toMap(), "source": source.dartName])
      }
    }
    if attributionHookWanted {
      sdk.onAttribution { [weak self] attribution in
        self?.attributionRelay.send(attribution.toMap())
      }
    }
    sdk.onError { [weak self] error in
      self?.onErrorSink?(toErrorMap(error))
    }
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]

    switch call.method {
    case "configure":
      guard let apiKey = args?["apiKey"] as? String else {
        result(FlutterError(code: "missingApiKey", message: "An API key is required to configure LinkTrail.", details: nil))
        return
      }
      // Report the wrapper in `X-LinkTrail-SDK` (flutter/<plugin version>) before the first request.
      if let sdkVersion = args?["sdkVersion"] as? String {
        LinkTrail.setSDKIdentifier(platform: "flutter", version: sdkVersion)
      }
      let optionsMap = args?["options"] as? [String: Any]
      autoHandleLinks = optionsMap?["autoHandleLinks"] as? Bool ?? true
      do {
        _ = try LinkTrail.configure(apiKey: apiKey, options: Self.parseOptions(optionsMap))
        attachHooks()
        // Replay a link that launched the app cold, before the SDK was configured.
        if let url = pendingLaunchURL {
          pendingLaunchURL = nil
          if autoHandleLinks { LinkTrail.shared?.handleDeepLink(url) }
        }
        result(nil)
      } catch {
        result(toFlutterError(error))
      }

    case "handleDeepLink":
      guard let urlString = args?["url"] as? String, let url = URL(string: urlString), let sdk = LinkTrail.shared else {
        result(false)
        return
      }
      result(sdk.handleDeepLink(url))

    case "resolveDeepLink":
      guard let urlString = args?["url"] as? String, let url = URL(string: urlString) else {
        result(FlutterError(code: "invalidArgument", message: "resolveDeepLink requires a valid url.", details: nil))
        return
      }
      guard let sdk = LinkTrail.shared else {
        result(FlutterError.notConfigured)
        return
      }
      Task {
        do {
          let link: LinkTrailDeepLink = try await sdk.handleDeepLink(url)
          result(link.toMap())
        } catch LinkTrailError.notALinkTrailURL {
          result(nil)
        } catch {
          result(toFlutterError(error))
        }
      }

    case "trackInstall":
      guard let sdk = LinkTrail.shared else {
        result(FlutterError.notConfigured)
        return
      }
      let force = args?["force"] as? Bool ?? false
      Task {
        do {
          result(try await sdk.trackInstall(force: force).toMap())
        } catch {
          result(toFlutterError(error))
        }
      }

    case "trackInstallWithClickToken":
      guard let sdk = LinkTrail.shared else {
        result(FlutterError.notConfigured)
        return
      }
      guard let token = args?["token"] as? String else {
        result(FlutterError(code: "invalidArgument", message: "trackInstallWithClickToken requires a token.", details: nil))
        return
      }
      let force = args?["force"] as? Bool ?? false
      Task {
        do {
          result(try await sdk.trackInstall(clickToken: token, force: force).toMap())
        } catch {
          result(toFlutterError(error))
        }
      }

    case "setConsent":
      LinkTrail.shared?.setConsent(args?["granted"] as? Bool ?? false)
      result(nil)

    case "trackEvent":
      guard let sdk = LinkTrail.shared else {
        result(FlutterError.notConfigured)
        return
      }
      guard let name = args?["name"] as? String else {
        result(FlutterError(code: "invalidArgument", message: "trackEvent requires a name.", details: nil))
        return
      }
      let value = args?["value"] as? Double
      let currency = args?["currency"] as? String
      Task {
        do {
          result(try await sdk.trackEvent(name: name, value: value, currency: currency).toMap())
        } catch {
          result(toFlutterError(error))
        }
      }

    case "getLastAttribution":
      result(LinkTrail.shared?.lastAttribution?.toMap())

    case "getLastDeepLink":
      result(LinkTrail.shared?.lastDeepLink?.toMap())

    case "requestTrackingAuthorization":
      guard let sdk = LinkTrail.shared else {
        result(false)
        return
      }
      Task { result(await sdk.requestTrackingAuthorization()) }

    case "registerForSKAdAttribution":
      LinkTrail.shared?.registerForSKAdAttribution()
      result(nil)

    case "updateConversionValue":
      let value = args?["value"] as? Int ?? 0
      let coarse = (args?["coarseValue"] as? String).flatMap(LinkTrailCoarseConversionValue.init(dartName:))
      LinkTrail.shared?.updateConversionValue(value, coarseValue: coarse)
      result(nil)

    case "resetForTesting":
      LinkTrail.resetForTesting()
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func parseOptions(_ map: [String: Any]?) -> LinkTrailOptions {
    guard let map else { return LinkTrailOptions() }
    let retryMap = map["retryPolicy"] as? [String: Any]
    let logLevel = (map["logLevel"] as? String).flatMap(LinkTrailLogLevel.init(dartName:)) ?? .info
    return LinkTrailOptions(
      logEnabled: map["logEnabled"] as? Bool ?? false,
      logLevel: logLevel,
      requestTimeout: ((map["requestTimeoutMillis"] as? NSNumber)?.doubleValue ?? 15_000) / 1000,
      retryPolicy: LinkTrailRetryPolicy(
        maxAttempts: (retryMap?["maxAttempts"] as? NSNumber)?.intValue ?? 3,
        baseDelay: ((retryMap?["baseDelayMillis"] as? NSNumber)?.doubleValue ?? 500) / 1000,
        maxDelay: ((retryMap?["maxDelayMillis"] as? NSNumber)?.doubleValue ?? 8_000) / 1000
      ),
      linkDomains: map["linkDomains"] as? [String] ?? [],
      autoTrackInstall: map["autoTrackInstall"] as? Bool ?? true,
      clickTokenSource: Self.parseClickTokenSource(map["clickTokenSource"] as? String),
      requireConsent: map["requireConsent"] as? Bool ?? true,
      autoTrackAppOpen: map["autoTrackAppOpen"] as? Bool ?? false
    )
  }

  /// Maps the Dart `LinkTrailClickTokenSource` enum name onto the native enum. Unknown values fall
  /// back to the SDK default (`pasteButton`) rather than silently picking the wrong source.
  private static func parseClickTokenSource(_ name: String?) -> LinkTrailClickTokenSource {
    switch name {
    case "automatic": return .automatic
    case "none": return .none
    default: return .pasteButton
    }
  }

  // -- Auto-capture (classic UIApplicationDelegate lifecycle). --

  public func application(_ application: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
    handleOrBufferLaunchURL(url)
  }

  public func application(
    _ application: UIApplication,
    continue userActivity: NSUserActivity,
    restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void
  ) -> Bool {
    guard userActivity.activityType == NSUserActivityTypeBrowsingWeb, let url = userActivity.webpageURL else {
      return false
    }
    return handleOrBufferLaunchURL(url)
  }

  // -- Auto-capture (iOS 13+ UIScene lifecycle — the path used on iOS 26). --

  /// Cold start: the app was launched from a killed state by a link, delivered in the scene's
  /// connection options. Fires before Dart configure(), so the URL is buffered and replayed.
  public func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    var handled = false
    for context in connectionOptions?.urlContexts ?? [] {
      handled = handleOrBufferLaunchURL(context.url) || handled
    }
    for activity in connectionOptions?.userActivities ?? [] where activity.activityType == NSUserActivityTypeBrowsingWeb {
      if let url = activity.webpageURL { handled = handleOrBufferLaunchURL(url) || handled }
    }
    return handled
  }

  /// Warm: a custom-scheme link opened while the app was already running.
  public func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    var handled = false
    for context in URLContexts {
      handled = handleOrBufferLaunchURL(context.url) || handled
    }
    return handled
  }

  /// Warm: a Universal Link opened while the app was already running.
  public func scene(_ scene: UIScene, continue userActivity: NSUserActivity) -> Bool {
    guard userActivity.activityType == NSUserActivityTypeBrowsingWeb, let url = userActivity.webpageURL else {
      return false
    }
    return handleOrBufferLaunchURL(url)
  }

  /// Handle the URL now if the SDK is configured, otherwise buffer it for replay after configure().
  @discardableResult
  private func handleOrBufferLaunchURL(_ url: URL) -> Bool {
    guard autoHandleLinks else { return false }
    if let sdk = LinkTrail.shared {
      return sdk.handleDeepLink(url)
    }
    pendingLaunchURL = url
    return true
  }
}

private final class LinkStreamHandler: NSObject, FlutterStreamHandler {
  private weak var plugin: LinktrailFlutterPlugin?
  init(plugin: LinktrailFlutterPlugin) { self.plugin = plugin }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    plugin?.linkHookWanted = true
    plugin?.linkRelay.attach { events($0) }
    plugin?.attachHooks()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    plugin?.linkRelay.detach()
    return nil
  }
}

private final class AttributionStreamHandler: NSObject, FlutterStreamHandler {
  private weak var plugin: LinktrailFlutterPlugin?
  init(plugin: LinktrailFlutterPlugin) { self.plugin = plugin }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    plugin?.attributionHookWanted = true
    plugin?.attributionRelay.attach { events($0) }
    plugin?.attachHooks()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    plugin?.attributionRelay.detach()
    return nil
  }
}

private final class ErrorStreamHandler: NSObject, FlutterStreamHandler {
  private weak var plugin: LinktrailFlutterPlugin?
  init(plugin: LinktrailFlutterPlugin) { self.plugin = plugin }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    plugin?.onErrorSink = events
    plugin?.attachHooks()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    plugin?.onErrorSink = nil
    return nil
  }
}

extension FlutterError {
  static var notConfigured: FlutterError {
    FlutterError(code: "notConfigured", message: "LinkTrail.configure() must be called before this method.", details: nil)
  }
}

extension LinkTrailDeepLink {
  fileprivate func toMap() -> [String: Any?] {
    [
      "slug": slug,
      "url": url,
      "deepLinkPath": deepLinkPath,
      "iosUrl": iosURL,
      "androidUrl": androidURL,
      "fallbackUrl": fallbackURL,
      "campaign": campaign,
      "channel": channel,
      "utm": utm,
      "customData": customData,
    ]
  }
}

extension LinkTrailAttribution {
  fileprivate func toMap() -> [String: Any?] {
    ["id": id, "attributed": attributed, "deepLink": deepLink?.toMap()]
  }
}

extension LinkTrailEventResult {
  fileprivate func toMap() -> [String: Any?] {
    ["id": id, "attributed": attributed]
  }
}

extension LinkTrailLinkSource {
  fileprivate var dartName: String {
    switch self {
    case .deferred: return "deferred"
    case .reengagement: return "reengagement"
    }
  }
}

extension LinkTrailLogLevel {
  fileprivate init?(dartName: String) {
    switch dartName {
    case "debug": self = .debug
    case "info": self = .info
    case "warning": self = .warning
    case "error": self = .error
    case "none": self = .none
    default: return nil
    }
  }
}

extension LinkTrailCoarseConversionValue {
  fileprivate init?(dartName: String) {
    switch dartName {
    case "low": self = .low
    case "medium": self = .medium
    case "high": self = .high
    default: return nil
    }
  }
}

/// Maps a caught native error to a `FlutterError` whose `code` matches the Dart `LinkTrailException` codes.
///
/// A free function rather than an `Error` extension: pattern-matching concrete `LinkTrailError`
/// cases against `Self` inside a protocol extension doesn't type-check (`Self` isn't statically
/// known to be `LinkTrailError`), but matching against a plain `Error`-typed parameter does.
private func toFlutterError(_ error: Error) -> FlutterError {
  let (code, details): (String, [String: Any?]) =
    switch error {
    case LinkTrailError.invalidURL(let url): ("invalidUrl", ["url": url])
    case LinkTrailError.transport(let message): ("transport", ["detail": message])
    case LinkTrailError.server(let statusCode, let body): ("server", ["statusCode": statusCode, "body": body])
    case LinkTrailError.decoding(let message): ("decoding", ["detail": message])
    case LinkTrailError.emptyResponse: ("emptyResponse", [:])
    case LinkTrailError.notALinkTrailURL: ("notALinkTrailUrl", [:])
    case LinkTrailError.missingAPIKey: ("missingApiKey", [:])
    case LinkTrailError.invalidAPIKey: ("invalidApiKey", [:])
    case LinkTrailError.invalidEvent(let reason): ("invalidEvent", ["reason": reason])
    default: ("unknown", [:])
    }
  return FlutterError(code: code, message: error.localizedDescription, details: details)
}

private func toErrorMap(_ error: Error) -> [String: Any?] {
  let flutterError = toFlutterError(error)
  return ["code": flutterError.code, "message": flutterError.message, "details": flutterError.details]
}

// MARK: - Paste button platform view

/// Factory for the `linktrail_flutter/paste_button` platform view.
final class LinkTrailPasteButtonFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    LinkTrailPasteButtonPlatformView(frame: frame, viewId: viewId, messenger: messenger, args: args)
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

/// Hosts Apple's native `UIPasteControl` (iOS 16+) themed to a caller-supplied color. The paste
/// target is the native `LinkTrailPasteButton` coordinator, so the tap gets the SDK's own handling
/// (`grantsConsent` semantics, then the install with the token); the pasted string is then
/// forwarded to Dart over a per-view method channel. Renders an empty view on
/// older iOS. Using `UIPasteControl` (rather than reading the clipboard directly) is what avoids the
/// system "Allow Paste" alert.
final class LinkTrailPasteButtonPlatformView: NSObject, FlutterPlatformView {
  private let container: UIView
  private let channel: FlutterMethodChannel
  // Stored as the base type so this class doesn't inherit the iOS 16 availability. UIPasteControl
  // holds its target weakly, so the view keeps it alive.
  private var target: UIResponder?

  init(frame: CGRect, viewId: Int64, messenger: FlutterBinaryMessenger, args: Any?) {
    container = UIView(frame: frame)
    channel = FlutterMethodChannel(name: "linktrail_flutter/paste_button/\(viewId)", binaryMessenger: messenger)
    super.init()

    container.backgroundColor = .clear
    let argMap = args as? [String: Any]
    let fillColor = (argMap?["color"] as? NSNumber).map { UIColor(argb: $0.uint32Value) }

    if #available(iOS 16.0, *) {
      var config = UIPasteControl.Configuration()
      config.displayMode = .labelOnly
      config.cornerStyle = .capsule
      config.baseForegroundColor = .white
      if let fillColor { config.baseBackgroundColor = fillColor }

      // nil (the default) = grant consent only while it is still undecided; never `true` by default.
      let grantsConsent = argMap?["grantsConsent"] as? Bool
      let coordinator = LinkTrailPasteButton(grantsConsent: grantsConsent) { [weak channel] token in
        channel?.invokeMethod("onToken", arguments: token)
      }.makeCoordinator()
      // The coordinator declares a paste configuration for text, which UIPasteControl needs to enable.

      let control = UIPasteControl(configuration: config)
      control.target = coordinator
      control.frame = container.bounds
      control.autoresizingMask = [.flexibleWidth, .flexibleHeight]

      container.addSubview(control)
      self.target = coordinator
    }
  }

  func view() -> UIView { container }
}

private extension UIColor {
  /// Builds a color from a 0xAARRGGBB integer (Flutter's `Color.value`).
  convenience init(argb: UInt32) {
    self.init(
      red: CGFloat((argb >> 16) & 0xFF) / 255,
      green: CGFloat((argb >> 8) & 0xFF) / 255,
      blue: CGFloat(argb & 0xFF) / 255,
      alpha: CGFloat((argb >> 24) & 0xFF) / 255)
  }
}
