/// Verbosity of the native SDK's internal logging.
enum LinkTrailLogLevel { debug, info, warning, error, none }

/// Coarse SKAdNetwork conversion value bucket (iOS-only).
enum LinkTrailCoarseConversionValue { low, medium, high }

/// How the iOS SDK reads the deferred-attribution click token from the clipboard.
/// iOS-only — ignored on Android, which uses the Play Install Referrer.
enum LinkTrailClickTokenSource {
  /// The token is read only when the user taps a [LinkTrailPasteButton]
  /// (`UIPasteControl`) — no system "Allow Paste" alert. Pair with
  /// `autoTrackInstall: false` so the install waits for the tap.
  pasteButton,

  /// The SDK reads the clipboard itself at install — no UI, but iOS shows the
  /// system "Allow Paste" alert on first launch.
  automatic,

  /// The clipboard is never read, so no click token is recovered. Deferred
  /// attribution falls back to whatever the backend can infer without it.
  none,
}

/// Where a delivered [LinkTrailDeepLink] came from.
enum LinkTrailLinkSource {
  /// The link was tapped before the app was installed (first launch).
  deferred,

  /// The link was tapped while the app was already installed.
  reengagement,
}

/// Retry behavior for the native SDK's network requests.
class LinkTrailRetryPolicy {
  const LinkTrailRetryPolicy({
    this.maxAttempts = 3,
    this.baseDelay = const Duration(milliseconds: 500),
    this.maxDelay = const Duration(seconds: 8),
  });

  /// No retries.
  static const disabled = LinkTrailRetryPolicy(maxAttempts: 1);

  final int maxAttempts;
  final Duration baseDelay;
  final Duration maxDelay;

  Map<String, Object?> toMap() => {
    'maxAttempts': maxAttempts,
    'baseDelayMillis': baseDelay.inMilliseconds,
    'maxDelayMillis': maxDelay.inMilliseconds,
  };
}

/// Configuration passed to [LinkTrail.configure].
class LinkTrailOptions {
  const LinkTrailOptions({
    this.logEnabled = false,
    this.logLevel = LinkTrailLogLevel.info,
    this.requestTimeout = const Duration(seconds: 15),
    this.retryPolicy = const LinkTrailRetryPolicy(),
    this.linkDomains = const [],
    this.autoTrackInstall = true,
    this.autoHandleLinks = true,
    this.requireConsent = true,
    this.clickTokenSource = LinkTrailClickTokenSource.pasteButton,
    this.autoTrackAppOpen = false,
  });

  final bool logEnabled;
  final LinkTrailLogLevel logLevel;
  final Duration requestTimeout;
  final LinkTrailRetryPolicy retryPolicy;

  /// Your **custom** link domains (e.g. `go.acme.com`), forwarded to both
  /// native SDKs. [LinkTrail.handleDeepLink] and the automatic link capture
  /// only claim `https` links on `linktrail.io`, `lktr.cc` or one of these
  /// hosts (or a subdomain of any); any other URL (`mailto:`, OAuth callbacks,
  /// `myapp://settings`) is ignored, makes no network call and does not reach
  /// [LinkTrail.onError]. Links on `*.linktrail.io` and
  /// `*.lktr.cc` need no entry. Entries are
  /// normalised natively (scheme, path and port dropped, lowercased); invalid
  /// ones are ignored with a warning.
  final List<String> linkDomains;

  /// Whether [LinkTrail.configure] fires an install/open event automatically.
  /// Set `false` to defer the install — required when using a
  /// [LinkTrailPasteButton] so the install waits for the token tap.
  final bool autoTrackInstall;

  /// Whether the plugin captures incoming links itself (default `true`): the
  /// link that launched the app (Android launch `Intent`, iOS open-URL /
  /// Universal Link / scene connection options; held until [LinkTrail.configure]
  /// on a cold start) and every later one (`onNewIntent`, iOS app and scene
  /// delegates), each passed to the native `handleDeepLink`. Set `false` to
  /// route links yourself with [LinkTrail.handleDeepLink] or
  /// [LinkTrail.resolveDeepLink]. Deferred (first-launch) links reach
  /// [LinkTrail.onLink] either way.
  final bool autoHandleLinks;

  /// Deny-by-default consent gating (GDPR / ePrivacy). When `true` (the
  /// default), the SDK holds the install and drops events until
  /// [LinkTrail.setConsent] `true` is called. Deep links still route without
  /// consent — only attribution/tracking is gated.
  final bool requireConsent;

  /// iOS-only: how the deferred-attribution click token is read from the
  /// clipboard. Ignored on Android (Play Install Referrer).
  final LinkTrailClickTokenSource clickTokenSource;

  /// Reports each app open (the cold start and every return to the foreground)
  /// so retention counts users who come back without a link. At most one
  /// request per 15 minutes, only with tracking consent. Default `false`:
  /// nothing is sent.
  final bool autoTrackAppOpen;

  Map<String, Object?> toMap() => {
    'logEnabled': logEnabled,
    'logLevel': logLevel.name,
    'requestTimeoutMillis': requestTimeout.inMilliseconds,
    'retryPolicy': retryPolicy.toMap(),
    'linkDomains': linkDomains,
    'autoTrackInstall': autoTrackInstall,
    'autoHandleLinks': autoHandleLinks,
    'requireConsent': requireConsent,
    'clickTokenSource': clickTokenSource.name,
    'autoTrackAppOpen': autoTrackAppOpen,
  };
}

/// A resolved deep link, as delivered via [LinkTrail.onLink] or returned by
/// [LinkTrail.handleDeepLink].
class LinkTrailDeepLink {
  const LinkTrailDeepLink({
    this.slug,
    this.url,
    this.deepLinkPath,
    this.iosUrl,
    this.androidUrl,
    this.fallbackUrl,
    this.campaign,
    this.channel,
    this.utm,
    this.customData,
  });

  factory LinkTrailDeepLink.fromMap(Map<Object?, Object?> map) {
    return LinkTrailDeepLink(
      slug: map['slug'] as String?,
      url: map['url'] as String?,
      deepLinkPath: map['deepLinkPath'] as String?,
      iosUrl: map['iosUrl'] as String?,
      androidUrl: map['androidUrl'] as String?,
      fallbackUrl: map['fallbackUrl'] as String?,
      campaign: map['campaign'] as String?,
      channel: map['channel'] as String?,
      utm: _stringMap(map['utm']),
      customData: _stringMap(map['customData']),
    );
  }

  final String? slug;
  final String? url;
  final String? deepLinkPath;
  final String? iosUrl;
  final String? androidUrl;
  final String? fallbackUrl;
  final String? campaign;
  final String? channel;
  final Map<String, String>? utm;

  /// The link's custom key/value data. Every value is a string: a nested
  /// object or array set on the link arrives as a compact JSON string
  /// (`{"x":1}`, `["a","b"]`), so decode it with `jsonDecode` when you need
  /// the structure. On iOS, object keys inside those strings are sorted.
  final Map<String, String>? customData;

  /// The path to route on, falling back to `/` when the link carries none.
  String get path => deepLinkPath ?? '/';

  /// Whether this link carries anything to route on beyond the bare host.
  bool get hasRoutableDestination => deepLinkPath != null && deepLinkPath != '/';

  Map<String, Object?> toMap() => {
    'slug': slug,
    'url': url,
    'deepLinkPath': deepLinkPath,
    'iosUrl': iosUrl,
    'androidUrl': androidUrl,
    'fallbackUrl': fallbackUrl,
    'campaign': campaign,
    'channel': channel,
    'utm': utm,
    'customData': customData,
  };

  static Map<String, String>? _stringMap(Object? value) {
    if (value == null) return null;
    return (value as Map<Object?, Object?>).map(
      (key, value) => MapEntry(key as String, value as String),
    );
  }
}

/// A [LinkTrailDeepLink] paired with where it came from — the payload of the
/// [LinkTrail.onLink] stream.
class LinkTrailLinkEvent {
  const LinkTrailLinkEvent(this.link, this.source);

  final LinkTrailDeepLink link;
  final LinkTrailLinkSource source;
}

/// The result of an install/open attribution call.
class LinkTrailAttribution {
  const LinkTrailAttribution({this.id, required this.attributed, this.deepLink});

  factory LinkTrailAttribution.fromMap(Map<Object?, Object?> map) {
    final deepLinkMap = map['deepLink'] as Map<Object?, Object?>?;
    return LinkTrailAttribution(
      id: map['id'] as int?,
      attributed: map['attributed'] as bool,
      deepLink: deepLinkMap == null ? null : LinkTrailDeepLink.fromMap(deepLinkMap),
    );
  }

  final int? id;
  final bool attributed;
  final LinkTrailDeepLink? deepLink;
}

/// The result of a [LinkTrail.trackEvent] call.
class LinkTrailEventResult {
  const LinkTrailEventResult({this.id, required this.attributed});

  factory LinkTrailEventResult.fromMap(Map<Object?, Object?> map) {
    return LinkTrailEventResult(id: map['id'] as int?, attributed: map['attributed'] as bool);
  }

  final int? id;
  final bool attributed;
}
