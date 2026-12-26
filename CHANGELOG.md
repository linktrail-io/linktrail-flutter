## 0.3.0

Wraps the native 0.3.0 SDKs (iOS `LinkTrailSDK 0.3.0`, Android `io.linktrail:sdk:0.3.0`).

- **The iOS SDK now ships inside the plugin for CocoaPods builds.** CocoaPods stopped accepting new
  versions on 2 December 2026, so `LinkTrailSDK` is no longer a separate pod. Run `pod install` after
  upgrading, and remove any `pod 'LinkTrailSDK'` line of your own. Swift Package Manager builds still
  fetch it from GitHub.
- **Links on `lktr.cc` are built in**, next to `linktrail.io`: no `linkDomains` entry is needed. Your app
  must list its host (`<label>.lktr.cc`) in Associated Domains and in its App Links intent filter.
- New option `autoTrackAppOpen` (default `false`): reports app opens for retention, at most once per 15
  minutes and only with tracking consent.
- `LinkTrailEvents`: recommended event names for `trackEvent`. Any other name still works.
- Native fixes: links whose slug is only whitespace or holds a control character are no longer claimed,
  and a malformed field in a server response no longer fails the response or makes up a value.

## 0.2.0

Wraps the native 0.2.0 SDKs: iOS `LinkTrailSDK ~> 0.2.0` (CocoaPods and SPM
`.upToNextMinor(from: "0.2.0")`) and Android `io.linktrail:sdk:0.2.0`. All four LinkTrail SDKs now
share one version.

- New error code `invalidEvent` (`LinkTrailInvalidEventException`, with `reason`). `trackEvent`
  reports it when the native SDK rejects its arguments: a blank `name`, a `value` that is NaN,
  infinite or negative, or a `currency` that isn't 3 letters. Nothing is sent. The message is the
  native one (`Invalid event: <reason>`); the plugin adds no checks of its own. Previously such
  calls failed at the server.
- iOS requests now send `X-LinkTrail-SDK: flutter/<plugin version>`, as Android already does.
- Other native 0.2.0 changes need no plugin API change; see the native changelogs.

## 0.1.1

Parity release with the React Native wrapper (still wraps the native 0.1.0 SDKs).

- **`onLink` / `onAttribution` never lose an early delivery.** The native callbacks are registered
  only once Dart first listens, so a deferred link stays saved natively until a listener exists.
  Links that arrive while no listener is attached are held (up to 10, oldest dropped, this process
  only) and delivered once, in order, to the next listener; the latest attribution is replayed.
- New `LinkTrail.resolveDeepLink(Uri)` returns the resolved `LinkTrailDeepLink`, or `null` for a
  non-LinkTrail URL. `handleDeepLink` still returns `bool`.
- New `LinkTrailOptions.autoHandleLinks` (default `true`, the existing behaviour): set `false` to
  stop the plugin capturing launch and incoming links.
- **Changed: errors carry the native message.** Every `LinkTrailException` has a camelCase `code`
  and the native SDK's own `message` instead of a wrapper-written one. New
  `LinkTrailNotConfiguredException` and `LinkTrailInvalidArgumentException` (previously
  `LinkTrailUnknownException`). `LinkTrailServerException` keeps `statusCode` and `body`. The
  subtype constructors now take the message (only matters if you construct them yourself).
- iOS SPM dependency pinned to `.upToNextMinor(from: "0.1.0")`, matching the podspec's `~> 0.1.0`.

## 0.1.0

Wraps the native 0.1.0 SDKs: iOS `LinkTrailSDK ~> 0.1.0` (CocoaPods and SPM) and Android
`io.linktrail:sdk:0.1.0`. Breaking changes; see "Upgrading to 0.1.0" in the README.

- **Breaking: custom link domains must be listed in `linkDomains`; `handleDeepLink` now ignores
  non-LinkTrail URLs.** Only `https` links on `linktrail.io` (or a subdomain) or a `linkDomains` host
  are claimed; anything else returns `false` with no request and no `onError`. `linkDomains` is
  forwarded to both native SDKs.
- **Breaking: `LinkTrailPasteButton` uses the native paste handling.** The tap records consent and
  sends the install with the click token itself, so `onToken` is now a side-effect hook (don't call
  `trackInstallWithClickToken` from it). New `grantsConsent` (`bool?`): `null` (default) grants
  consent only while it is still undecided, `true` always grants, `false` never touches consent.
- **`customData`:** nested objects and arrays arrive as compact JSON strings on both platforms
  (the type stays `Map<String, String>`); decode them with `jsonDecode`.
- Android requests send `X-LinkTrail-SDK: flutter/<plugin version>`. iOS still reports
  `ios/<version>`: the published `LinkTrailSDK` 0.1.0 binary doesn't export its wrapper hook yet.
  New `linkTrailFlutterVersion` constant, kept equal to `pubspec.yaml` by a test.
- Native behaviour picked up with this bump: `configure` is a safe singleton, `setConsent(false)`
  always wins, invalid retry options are clamped instead of throwing, SDK state is no longer backed
  up, rejected (non-retryable) events are dropped instead of queued, and log levels read `WARNING`.

## 0.0.4

- Bumped the wrapped iOS SDK to `LinkTrailSDK ~> 0.0.12` (Android stays on `io.linktrail:sdk:0.0.5`).
- New `LinkTrailClickTokenSource.none` — opts out of reading the clipboard entirely, so no click
  token is recovered for deferred attribution. Previously an unrecognized value silently fell back
  to `pasteButton`; the native mapping now handles every case explicitly.

## 0.0.3

- Bumped the wrapped native SDKs: iOS `LinkTrailSDK ~> 0.0.10`, Android `io.linktrail:sdk:0.0.5`.
- **Consent gating (GDPR / ePrivacy):** new `LinkTrailOptions.requireConsent` (deny-by-default) and
  `LinkTrail.setConsent(bool)`. The SDK holds the install and drops events until consent is granted;
  deep links still route. No consent getter — replay it from your own storage each launch.
- **Deferred attribution (iOS):** new `LinkTrailOptions.clickTokenSource`
  (`pasteButton` / `automatic`), `LinkTrail.trackInstallWithClickToken(token)`, and a
  `LinkTrailPasteButton` widget hosting Apple's `UIPasteControl` (iOS 16+; renders nothing on
  Android).
- Documented `linkDomains` re-engagement host gating and the cold-start "wire `onLink` before
  `await`" rule.
- Example: full first-launch consent flow (Allow / Deny / Skip + paste button), persisted with
  `shared_preferences` and replayed after `configure`.

## 0.0.2

- Relicensed under MIT.
- Docs: install via the pub.dev package name (`flutter pub add linktrail_flutter`); the git
  dependency is now just a pre-publish fallback.

## 0.0.1

Initial release — a Flutter plugin wrapping the native LinkTrail Android and iOS SDKs for mobile
attribution and deferred deep linking.

- One Dart API (`LinkTrail`) across Android and iOS, wrapping `io.linktrail:sdk` (Maven Central) and
  `LinkTrailSDK` (CocoaPods).
- `configure`, plus `onLink` / `onAttribution` / `onError` broadcast streams (backed by platform
  `EventChannel`s).
- `handleDeepLink`, `trackInstall`, `trackEvent`, `lastAttribution`, `lastDeepLink`, and iOS-only
  App Tracking Transparency / SKAdNetwork helpers.
- Automatic deep-link capture — App Links, Universal Links, and custom schemes — with no
  `MainActivity` / `AppDelegate` boilerplate, on both cold start and while running.
- iOS 13+ UIScene lifecycle support (works on iOS 26 `FlutterSceneDelegate`).
- Typed `LinkTrailException` errors.
- Platforms: Android (min SDK 26), iOS 15+.
