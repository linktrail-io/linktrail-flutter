import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:linktrail_flutter/linktrail_flutter.dart';

void main() {
  test('autoTrackAppOpen is off by default and sent to the native SDK', () {
    expect(const LinkTrailOptions().toMap()['autoTrackAppOpen'], isFalse);
    expect(const LinkTrailOptions(autoTrackAppOpen: true).toMap()['autoTrackAppOpen'], isTrue);
  });

  test('both native bridges read autoTrackAppOpen, off when missing', () {
    expect(
      File('android/src/main/kotlin/io/linktrail/linktrail_flutter/LinktrailFlutterPlugin.kt').readAsStringSync(),
      contains('autoTrackAppOpen = map["autoTrackAppOpen"] as? Boolean ?: false'),
    );
    expect(
      File('ios/linktrail_flutter/Sources/linktrail_flutter/LinktrailFlutterPlugin.swift').readAsStringSync(),
      contains('autoTrackAppOpen: map["autoTrackAppOpen"] as? Bool ?? false'),
    );
  });

  // The list is the contract shared with the native SDKs and the dashboard.
  test('LinkTrailEvents has the recommended names', () {
    expect(
      [
        LinkTrailEvents.signUp,
        LinkTrailEvents.login,
        LinkTrailEvents.tutorialComplete,
        LinkTrailEvents.startTrial,
        LinkTrailEvents.subscribe,
        LinkTrailEvents.purchase,
        LinkTrailEvents.addToCart,
        LinkTrailEvents.beginCheckout,
        LinkTrailEvents.search,
        LinkTrailEvents.share,
      ],
      [
        'sign_up',
        'login',
        'tutorial_complete',
        'start_trial',
        'subscribe',
        'purchase',
        'add_to_cart',
        'begin_checkout',
        'search',
        'share',
      ],
    );
  });

  test('the bundled iOS SDK, Package.swift and the Android pin are the same version', () {
    final bundled = File('ios/Frameworks/LinkTrailSDK.version').readAsStringSync().trim();
    expect(bundled, '0.3.0');
    expect(File('ios/linktrail_flutter/Package.swift').readAsStringSync(), contains('from: "$bundled"'));
    expect(File('android/build.gradle.kts').readAsStringSync(), contains('io.linktrail:sdk:$bundled'));
    final podspec = File('ios/linktrail_flutter.podspec').readAsStringSync();
    expect(podspec, contains("s.vendored_frameworks = 'Frameworks/LinkTrailSDK.xcframework'"));
    expect(podspec, isNot(contains("s.dependency 'LinkTrailSDK'")));
  });
}
