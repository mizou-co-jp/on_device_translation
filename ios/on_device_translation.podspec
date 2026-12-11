#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint on_device_translation.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'on_device_translation'
  s.version          = '0.1.0'
  s.summary          = 'Flutter bindings for Apple Translation (on-device, iOS 26).'
  s.description      = <<-DESC
Flutter bindings for Apple's Translation and NaturalLanguage frameworks:
on-device translation, language availability, downloads and detection.
                       DESC
  s.homepage         = 'https://github.com/mizou-co-jp/on_device_translation'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'mizou' => 'https://github.com/mizou-co-jp' }
  s.source           = { :path => '.' }
  s.source_files = 'on_device_translation/Sources/on_device_translation/**/*.swift'
  s.dependency 'Flutter'
  s.platform = :ios, '26.0'
  s.frameworks = 'Translation', 'NaturalLanguage', 'SwiftUI'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.9'

  s.resource_bundles = {'on_device_translation_privacy' => ['on_device_translation/Sources/on_device_translation/PrivacyInfo.xcprivacy']}
end
