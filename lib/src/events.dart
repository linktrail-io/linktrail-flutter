/// Recommended event names for `LinkTrail.trackEvent`. They let the LinkTrail
/// dashboard offer ready-made funnels for your app. Guidance only: any other
/// name still works. Same list as the native SDKs' `LinkTrailEvents`.
abstract final class LinkTrailEvents {
  /// An account is created.
  static const String signUp = 'sign_up';

  /// A returning user signs in.
  static const String login = 'login';

  /// Onboarding finished.
  static const String tutorialComplete = 'tutorial_complete';

  /// A free trial starts.
  /// `value` and `currency` are optional (the price after the trial).
  static const String startTrial = 'start_trial';

  /// A paid subscription starts or a trial converts.
  /// Counts as revenue only with `value` and `currency`.
  static const String subscribe = 'subscribe';

  /// A one-off payment succeeds.
  /// Counts as revenue only with `value` and `currency`.
  static const String purchase = 'purchase';

  /// An item is added to a cart.
  /// `value` and `currency` are optional.
  static const String addToCart = 'add_to_cart';

  /// Checkout starts.
  /// `value` and `currency` are optional.
  static const String beginCheckout = 'begin_checkout';

  /// A search is run.
  /// Never send the search text: it can be personal data.
  static const String search = 'search';

  /// Content is shared.
  static const String share = 'share';
}
