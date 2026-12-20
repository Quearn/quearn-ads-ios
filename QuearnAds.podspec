Pod::Spec.new do |s|
  s.name         = 'QuearnAds'
  s.version      = '1.0.0'
  s.summary      = 'Quearn ads for iPhone and iPad: banners, full-screen and rewarded ads, native ads.'
  s.description  = 'Show Quearn ads in a Swift app (UIKit and SwiftUI). No tracking, no advertising id, no cookies.'
  s.homepage     = 'https://github.com/Quearn/quearn-ads-ios'
  s.documentation_url = 'https://quearn.com/advertise/publishers/integrations/ios/'
  s.license      = { :type => 'MIT', :file => 'LICENSE' }
  s.author       = { 'Quearn' => 'https://quearn.com' }
  s.source       = { :git => 'https://github.com/Quearn/quearn-ads-ios.git', :tag => s.version.to_s }
  s.platform     = :ios, '13.0'
  s.swift_versions = ['5.5', '5.9', '6.0']
  s.source_files = 'Sources/**/*.swift'
  s.frameworks   = 'UIKit', 'AVFoundation', 'SafariServices'
  s.weak_frameworks = 'SwiftUI'
  s.resource_bundles = { 'QuearnAdsPrivacy' => ['Sources/QuearnAds/PrivacyInfo.xcprivacy'] }
end
