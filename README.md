<p align="center"><a href="https://quearn.com/advertise/publishers/"><img src="https://quearn.com/quearn-logo.png" width="180" alt="Quearn"></a></p>

<p align="center"><strong>Ads for your iPhone and iPad app, from the Quearn publisher network.</strong></p>

# Quearn Ads for iPhone and iPad

Swift kit (iOS 13+), UIKit and SwiftUI. Banners, interstitials, rewarded ads and native ads from the Quearn publisher network. No tracking, no advertising id, no cookies.

## Install

Swift Package Manager (recommended). In Xcode choose **File > Add Package Dependencies…**, paste
`https://github.com/Quearn/quearn-ads-ios`, keep **Up to Next Major Version** from `1.0.0`, press **Add Package** and
tick the **QuearnAds** library for your app target. In a `Package.swift`:

```swift
.package(url: "https://github.com/Quearn/quearn-ads-ios.git", from: "1.0.0")
// and in your target: .product(name: "QuearnAds", package: "quearn-ads-ios")
```

CocoaPods, straight from GitHub (the CocoaPods trunk no longer accepts new pods):

```ruby
pod 'QuearnAds', :git => 'https://github.com/Quearn/quearn-ads-ios.git', :tag => '1.0.0'
```

## Set up

Add your publisher id to Info.plist:

```xml
<key>QuearnPublisherID</key>
<string>qpub-0000000000000000</string>
```

```swift
import QuearnAds
QuearnAds.start()                 // or QuearnAds.start(publisherId: "qpub-…")
```

Debug builds (`#if DEBUG`) ask for test ads automatically; override with `QuearnAds.testMode = false/true`. Test ads work before your app is approved.

## Ads

```swift
// SwiftUI
QuearnBanner(unit: "qpub-…/…", size: .banner320x50)

// UIKit
let banner = QuearnBannerView(unit: "qpub-…/…", size: .banner320x50)
view.addSubview(banner); banner.load()

// Interstitial
let ad = try await QuearnInterstitial.load(unit: "qpub-…/…")
ad.show(from: self)

// Rewarded: the closure runs only when Quearn confirms the reward
let rewarded = try await QuearnRewarded.load(unit: "qpub-…/…")
rewarded.show(from: self) { reward in grant(reward.amount) }

// Native: draw it yourself
let native = try await QuearnNativeAd.load(unit: "qpub-…/…")
titleLabel.text = native.headline
native.register(container: cardView, clickViews: [ctaButton])
cardView.addSubview(native.makeAdChoicesView())   // "Ad · Ads by Quearn"
```

`load` throws `QuearnAdError`; its `code` is the reason (`no_fill`, `property_pending`, `capped`, `wrong_format`, …). Banner sizes: `.banner320x50`, `.largeBanner320x100`, `.mediumRectangle300x250`, `.leaderboard728x90`, `.adaptive`. Each unit id works on one platform: use the unit you made for your iOS app.

## Rules the kit follows

- Sends its own `User-Agent` (`… QuearnSDK/1.0.0 (iOS)`) on every request.
- No new request for the same slot within 30 s after `no_fill`; waits `retryAfter` after `slow_down`; banners refresh every 60 s, only while on screen.
- Impression when drawn, viewable after 50% on screen for 1 s (video 2 s); rewards only when the answer says `rewarded: true`.
- Interstitials: close button after 5 s, at least 60 s (or the unit's gap) between two full-screen ads. Rewarded: closing early asks "Leave without your reward?".
- While a full-screen ad is up the kit takes the audio session; it posts `QuearnAds.willPresentNotification` and `QuearnAds.didDismissNotification` so you can pause your own audio.
- `QuearnAds.reduceMotion = true` turns video autoplay in banners and animations off. The kit never reads the system setting.
- Consent: reads IAB TCF and US privacy strings from UserDefaults; or set `QuearnAds.consent`. Apps for children: `QuearnAds.childDirected = true`.
- Privacy manifest included (no tracking; UserDefaults reason CA92.1 for the consent strings and the random install id).

## Verify ownership

Publish `app-ads.txt` on your developer website: `quearn.com, qpub-…, DIRECT`.

## Status

Version 1.0.0 is beta: the core builds and is checked on macOS; the UIKit layer has not yet been built in Xcode or run on a device.

## Licence

MIT. See [LICENSE](LICENSE).
