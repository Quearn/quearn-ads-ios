#if canImport(UIKit)
import UIKit
#if canImport(QuearnAdsCore)
import QuearnAdsCore
#endif

enum QuearnPresenter {
    private static var active = false

    static func present(_ ad: NetworkAd, rewarded: Bool, from vc: UIViewController?, callbacks: FullScreenCallbacks, onReward: @escaping (QuearnReward) -> Void) -> QuearnAdError? {
        if active { return .alreadyShowing }
        if !rewarded {
            let left = QuearnFullScreenGap.shared.secondsLeft(minGapSec: ad.minGapSec)
            if left > 0 { return .tooSoon }
        }
        guard let top = QuearnUI.topViewController(from: vc ?? nil), top.view.window != nil else { return .noViewController }
        active = true
        NotificationCenter.default.post(name: QuearnAds.willPresentNotification, object: nil)
        let player = FullScreenViewController(
            ad: ad, rewarded: rewarded,
            onShown: { callbacks.onShown?() },
            onClicked: { callbacks.onClicked?() },
            onReward: onReward,
            onDismissed: {
                active = false
                QuearnFullScreenGap.shared.ended()
                NotificationCenter.default.post(name: QuearnAds.didDismissNotification, object: nil)
                callbacks.onDismissed?()
            })
        top.present(player, animated: !QuearnConfig.shared.reduceMotion)
        return nil
    }
}

/// Optional callbacks of a full-screen ad. All run on the main thread.
public final class FullScreenCallbacks {
    public var onShown: (() -> Void)?
    public var onClicked: (() -> Void)?
    public var onDismissed: (() -> Void)?
    public var onFailedToShow: ((QuearnAdError) -> Void)?
    public init() {}
}

/// A full-screen ad shown between screens.
/// `let ad = try await QuearnInterstitial.load(unit: "qpub-…/…"); ad.show(from: viewController)`
public final class QuearnInterstitial {
    public let callbacks = FullScreenCallbacks()
    private let ad: NetworkAd
    private let loadedAt = ProcessInfo.processInfo.systemUptime
    private var used = false
    private init(_ ad: NetworkAd) { self.ad = ad }

    /// Throws a `QuearnAdError` (`no_fill`, `property_pending`, …); the code is the server's reason.
    public static func load(unit: String) async throws -> QuearnInterstitial {
        try QuearnAds.ensureStarted()
        let ad = try await QuearnLoader.shared.load(unit: unit, kind: .interstitial)
        QuearnLoader.shared.markShown(ad.id)
        return QuearnInterstitial(ad)
    }

    /// Whether the ad can show now: not used, not expired, and the gap since the last full-screen ad has passed.
    public var isReady: Bool { !used && !expired && QuearnFullScreenGap.shared.secondsLeft(minGapSec: ad.minGapSec) == 0 }
    private var expired: Bool { ProcessInfo.processInfo.systemUptime - loadedAt > Double(max(180, ad.expiresIn) - 120) }

    public func show(from viewController: UIViewController? = nil) {
        guard !used else { return fail(.alreadyShowing) }
        if expired { return fail(.expired) }
        if let e = QuearnPresenter.present(ad, rewarded: false, from: viewController, callbacks: callbacks, onReward: { _ in }) { return fail(e) }
        used = true
    }
    private func fail(_ e: QuearnAdError) { callbacks.onFailedToShow?(e) }
}

/// A full-screen ad the viewer chooses to watch for a reward.
/// `let ad = try await QuearnRewarded.load(unit: "qpub-…/…"); ad.show(from: vc) { reward in grant(reward) }`
public final class QuearnRewarded {
    public let callbacks = FullScreenCallbacks()
    public let reward: QuearnReward
    private let ad: NetworkAd
    private let loadedAt = ProcessInfo.processInfo.systemUptime
    private var used = false
    private init(_ ad: NetworkAd) {
        self.ad = ad
        reward = QuearnReward(amount: ad.reward?.amount ?? 1, label: ad.reward?.label ?? "")
    }

    public static func load(unit: String) async throws -> QuearnRewarded {
        try QuearnAds.ensureStarted()
        let ad = try await QuearnLoader.shared.load(unit: unit, kind: .rewarded)
        QuearnLoader.shared.markShown(ad.id)
        return QuearnRewarded(ad)
    }

    public var isReady: Bool { !used && !expired }
    private var expired: Bool { ProcessInfo.processInfo.systemUptime - loadedAt > Double(max(180, ad.expiresIn) - 120) }

    /// `onReward` runs once, and only after the network confirmed the reward (`rewarded: true`).
    public func show(from viewController: UIViewController? = nil, onReward: @escaping (QuearnReward) -> Void) {
        guard !used else { return callbacks.onFailedToShow?(.alreadyShowing) ?? () }
        if expired { return callbacks.onFailedToShow?(.expired) ?? () }
        if let e = QuearnPresenter.present(ad, rewarded: true, from: viewController, callbacks: callbacks, onReward: onReward) {
            return callbacks.onFailedToShow?(e) ?? ()
        }
        used = true
    }
}
#endif
