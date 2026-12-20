#if canImport(UIKit)
import UIKit
#if canImport(QuearnAdsCore)
import QuearnAdsCore
#endif

/// A native ad: you draw it with your own views.
/// `let ad = try await QuearnNativeAd.load(unit: "qpub-…/…")`, fill your labels, then
/// `ad.register(container: view, clickViews: [button])`.
public final class QuearnNativeAd {
    public let headline: String
    public let body: String
    public let callToAction: String
    public let advertiser: String
    public let advertiserDomain: String
    public let imageURL: URL?
    public let logoURL: URL?
    /// "Ads by Quearn" must be visible; `makeAdChoicesView()` gives you a ready-made one.
    public let aboutURL: URL
    public var onClicked: (() -> Void)?

    private let ad: NetworkAd
    private var monitor: QuearnViewMonitor?
    private weak var container: UIView?
    private weak var host: UIViewController?
    private var targets: [(UIView, UIGestureRecognizer?)] = []
    private var tapper: Tapper?

    private init(_ ad: NetworkAd) {
        self.ad = ad
        headline = ad.headline; body = ad.body; callToAction = ad.cta.isEmpty ? "Learn more" : ad.cta
        advertiser = ad.advertiser.name; advertiserDomain = ad.advertiser.domain
        imageURL = ad.imageURL; logoURL = ad.advertiser.logo.flatMap { QuearnWire.webURL($0) }
        aboutURL = QuearnWire.webURL(ad.about) ?? URL(string: QuearnWire.defaultAbout)!
    }

    public static func load(unit: String) async throws -> QuearnNativeAd {
        try QuearnAds.ensureStarted()
        let ad = try await QuearnLoader.shared.load(unit: unit, kind: .native)
        QuearnLoader.shared.markShown(ad.id)
        return QuearnNativeAd(ad)
    }

    /// Loads a picture (the ad's image or logo) for your image view.
    public func loadImage(_ url: URL?, into imageView: UIImageView) {
        QuearnImages.shared.load(url) { [weak imageView] img in imageView?.image = img }
    }

    /// A small "Ad · Ads by Quearn" label that opens the about page; add it somewhere visible in your layout.
    public func makeAdChoicesView() -> UIView {
        let b = QuearnUI.link("Ad · Ads by Quearn", size: 10)
        let t = Tapper { [weak self] in QuearnClicks.about(self?.ad, from: self?.host) }
        objc_setAssociatedObject(b, &Self.key, t, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        b.addTarget(t, action: #selector(Tapper.fire), for: .touchUpInside)
        return b
    }
    private static var key = 0

    /// Starts counting the ad inside `container` and makes `clickViews` open the advertiser's page.
    public func register(container: UIView, clickViews: [UIView], viewController: UIViewController? = nil) {
        unregister()
        self.container = container; host = viewController
        let t = Tapper { [weak self] in self?.tapped() }
        tapper = t
        for v in clickViews {
            if let c = v as? UIControl {
                c.addTarget(t, action: #selector(Tapper.fire), for: .touchUpInside)
                targets.append((v, nil))
            } else {
                let g = UITapGestureRecognizer(target: t, action: #selector(Tapper.fire))
                v.isUserInteractionEnabled = true
                v.addGestureRecognizer(g)
                targets.append((v, g))
            }
        }
        let ad = self.ad
        let m = QuearnViewMonitor(view: container, ad: ad,
                                  onImpression: { QuearnEvents.shared.impression(ad) },
                                  onViewable: { ms in QuearnEvents.shared.viewable(ad, ms: ms) })
        monitor = m; m.start()
    }

    public func unregister() {
        monitor?.stop(); monitor = nil
        for (v, g) in targets {
            if let g = g { v.removeGestureRecognizer(g) }
            else if let c = v as? UIControl, let t = tapper { c.removeTarget(t, action: #selector(Tapper.fire), for: .touchUpInside) }
        }
        targets = []; tapper = nil
    }

    private func tapped() {
        onClicked?()
        QuearnClicks.open(ad, from: host)
    }

    deinit { monitor?.stop() }
}

final class Tapper: NSObject {
    let block: () -> Void
    init(_ b: @escaping () -> Void) { block = b }
    @objc func fire() { block() }
}
#endif
