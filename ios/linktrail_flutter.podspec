#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint linktrail_flutter.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'linktrail_flutter'
  s.version          = '0.3.0'
  s.summary          = 'A new Flutter plugin project.'
  s.description      = <<-DESC
A new Flutter plugin project.
                       DESC
  s.homepage         = 'http://example.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Your Company' => 'email@example.com' }
  s.source           = { :path => '.' }
  s.source_files = 'linktrail_flutter/Sources/linktrail_flutter/**/*'
  s.dependency 'Flutter'
  # The native LinkTrail iOS SDK, bundled for apps that build with CocoaPods: trunk accepts no new
  # versions, so it can't be a pod dependency. Update it with scripts/update-ios-sdk.sh, together with
  # linktrail_flutter/Package.swift (Swift Package Manager builds fetch it from GitHub instead).
  s.vendored_frameworks = 'Frameworks/LinkTrailSDK.xcframework'
  s.platform = :ios, '15.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'

  # If your plugin requires a privacy manifest, for example if it uses any
  # required reason APIs, update the PrivacyInfo.xcprivacy file to describe your
  # plugin's privacy impact, and then uncomment this line. For more information,
  # see https://developer.apple.com/documentation/bundleresources/privacy_manifest_files
  # s.resource_bundles = {'linktrail_flutter_privacy' => ['linktrail_flutter/Sources/linktrail_flutter/PrivacyInfo.xcprivacy']}
end
