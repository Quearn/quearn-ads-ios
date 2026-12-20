#if canImport(UIKit)
import UIKit
#if canImport(QuearnAdsCore)
import QuearnAdsCore
#endif

/// A banner. `let b = QuearnBannerView(unit: "qpub-…/…", size: .banner320x50); view.addSubview(b); b.load()`
/// It refreshes about every 60 seconds while it is on screen.
public final class QuearnBannerView: UIView {
    public let unit: String
    public let size: QuearnAdSize
    /// Called on the main thread.
    public var onLoaded: ((NetworkAd) -> Void)?
    public var onFailed: ((QuearnAdError) -> Void)?
    public var onClicked: (() -> Void)?
    /// The view controller the in-app browser opens over. Defaults to the top one.
    public weak var rootViewController: UIViewController?

    private let content = AdContentView()
    private var monitor: QuearnViewMonitor?
    private var refresh: Timer?
    private var loading = false
    private var destroyed = false
    private var lastLoad: TimeInterval = 0

    public init(unit: String, size: QuearnAdSize = .banner320x50) {
        self.unit = unit; self.size = size
        super.init(frame: CGRect(x: 0, y: 0, width: max(size.width, 320), height: max(size.height, 50)))
        setup()
    }
    public required init?(coder: NSCoder) { fatalError("Use QuearnBannerView(unit:size:)") }

    private func setup() {
        clipsToBounds = true
        content.frame = bounds
        content.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        content.isHidden = true
        content.onTap = { [weak self] in self?.tapped() }
        content.onAbout = { [weak self] in QuearnClicks.about(self?.content.ad, from: self?.rootViewController) }
        addSubview(content)
        NotificationCenter.default.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    public override var intrinsicContentSize: CGSize {
        if size == .adaptive {
            let w = superview?.bounds.width ?? bounds.width
            return CGSize(width: UIView.noIntrinsicMetric, height: w >= 728 ? 90 : 50)
        }
        return CGSize(width: size.width, height: size.height)
    }

    /// Asks for an ad and shows it.
    public func load() {
        guard !destroyed, !loading else { return }
        do { try QuearnAds.ensureStarted() } catch { onFailed?((error as? QuearnAdError) ?? .notStarted); return }
        loading = true
        let w = Int(bounds.width), h = Int(bounds.height)
        Task {
            do {
                let ad = try await QuearnLoader.shared.load(unit: unit, kind: .banner, size: size == .adaptive ? nil : size, width: w, height: h)
                await MainActor.run { self.display(ad) }
            } catch {
                await MainActor.run {
                    self.loading = false
                    self.onFailed?((error as? QuearnAdError) ?? .network)
                    self.scheduleRefresh()   // a no_fill is not asked again within 30 s; the loader enforces it
                }
            }
        }
    }

    private func display(_ ad: NetworkAd) {
        loading = false
        guard !destroyed else { return }
        monitor?.stop()
        content.stop()
        content.isHidden = false
        content.onDrawn = { [weak self] in self?.drawn(ad) }
        content.show(ad)
        QuearnLoader.shared.markShown(ad.id)
        lastLoad = ProcessInfo.processInfo.systemUptime
        onLoaded?(ad)
        scheduleRefresh()
    }

    private func drawn(_ ad: NetworkAd) {
        let m = QuearnViewMonitor(view: self, ad: ad,
                                  onImpression: { QuearnEvents.shared.impression(ad) },
                                  onViewable: { ms in QuearnEvents.shared.viewable(ad, ms: ms) })
        monitor = m
        m.start()
        content.setPlaying(true)
    }

    private func tapped() {
        guard let ad = content.ad else { return }
        onClicked?()
        QuearnClicks.open(ad, from: rootViewController)
    }

    private func scheduleRefresh() {
        refresh?.invalidate()
        refresh = Timer.scheduledTimer(withTimeInterval: QuearnLoader.bannerRefresh, repeats: false) { [weak self] _ in
            guard let self = self, !self.destroyed else { return }
            // Only while visible: on screen and the app in the foreground.
            if self.window != nil && QuearnUI.appActive && QuearnViewMonitor.visibleFraction(self) > 0 { self.load() } else { self.scheduleRefresh() }
        }
    }

    @objc private func becameActive() {
        guard !destroyed, window != nil, ProcessInfo.processInfo.systemUptime - lastLoad > QuearnLoader.bannerRefresh else { return }
        load()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        content.setPlaying(window != nil)
    }

    /// Stops refreshing and tracking. Call when the screen goes away (also called on deinit).
    public func destroy() {
        destroyed = true
        refresh?.invalidate(); refresh = nil
        monitor?.stop(); monitor = nil
        content.stop()
        NotificationCenter.default.removeObserver(self)
    }

    deinit { destroy() }
}

#if canImport(SwiftUI)
import SwiftUI

/// SwiftUI banner: `QuearnBanner(unit: "qpub-…/…", size: .banner320x50)`
@available(iOS 13.0, *)
public struct QuearnBanner: View {
    private let unit: String
    private let size: QuearnAdSize
    public init(unit: String, size: QuearnAdSize = .banner320x50) { self.unit = unit; self.size = size }

    public var body: some View {
        Representable(unit: unit, size: size)
            .frame(minWidth: size == .adaptive ? 0 : CGFloat(size.width), maxWidth: size == .adaptive ? .infinity : CGFloat(size.width),
                   minHeight: size == .adaptive ? 50 : CGFloat(size.height), maxHeight: size == .adaptive ? 50 : CGFloat(size.height))
    }

    private struct Representable: UIViewRepresentable {
        let unit: String
        let size: QuearnAdSize
        func makeUIView(context: Context) -> QuearnBannerView {
            let v = QuearnBannerView(unit: unit, size: size)
            v.load()
            return v
        }
        func updateUIView(_ uiView: QuearnBannerView, context: Context) {}
        static func dismantleUIView(_ uiView: QuearnBannerView, coordinator: ()) { uiView.destroy() }
    }
}
#endif
#endif
