#if canImport(UIKit)
import UIKit
import AVFoundation
import SafariServices
#if canImport(QuearnAdsCore)
import QuearnAdsCore
#endif

/// Pictures: loaded with an ephemeral session and kept in a small memory cache.
final class QuearnImages {
    static let shared = QuearnImages()
    private let cache = NSCache<NSURL, UIImage>()
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil; c.httpShouldSetCookies = false; c.timeoutIntervalForRequest = 12
        return URLSession(configuration: c)
    }()

    func load(_ url: URL?, _ done: @escaping (UIImage?) -> Void) {
        guard let url = url else { return done(nil) }
        if let hit = cache.object(forKey: url as NSURL) { return done(hit) }
        var r = URLRequest(url: url)
        r.setValue(QuearnConfig.shared.userAgent, forHTTPHeaderField: "User-Agent")
        session.dataTask(with: r) { [weak self] data, _, _ in
            let img = data.flatMap { UIImage(data: $0) }
            if let img = img { self?.cache.setObject(img, forKey: url as NSURL) }
            DispatchQueue.main.async { done(img) }
        }.resume()
    }
}

/// Opens the advertiser's page in an in-app browser tab: the click event first, the click link after 2.5 s.
enum QuearnClicks {
    static func open(_ ad: NetworkAd, from host: UIViewController?, done: (() -> Void)? = nil) {
        Task {
            let url = await QuearnEvents.shared.clickTarget(ad)
            DispatchQueue.main.async {
                guard let url = url, let top = QuearnUI.topViewController(from: host) else { done?(); return }
                let safari = SFSafariViewController(url: url)
                let bridge = SafariBridge(done: done)
                safari.delegate = bridge
                objc_setAssociatedObject(safari, &bridgeKey, bridge, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                top.present(safari, animated: !QuearnConfig.shared.reduceMotion)
            }
        }
    }
    static func about(_ ad: NetworkAd?, from host: UIViewController?) {
        let s = ad?.about ?? QuearnWire.defaultAbout
        guard let u = QuearnWire.webURL(s) ?? URL(string: QuearnWire.defaultAbout), let top = QuearnUI.topViewController(from: host) else { return }
        top.present(SFSafariViewController(url: u), animated: !QuearnConfig.shared.reduceMotion)
    }
    private static var bridgeKey = 0
}

private final class SafariBridge: NSObject, SFSafariViewControllerDelegate {
    let done: (() -> Void)?
    init(done: (() -> Void)?) { self.done = done }
    func safariViewControllerDidFinish(_ controller: SFSafariViewController) { done?() }
}

/// Measures how much of a view is on screen and reports impression and viewable once each.
final class QuearnViewMonitor {
    private weak var view: UIView?
    private var model: QuearnViewability
    private var timer: Timer?
    private let onImpression: () -> Void
    private let onViewable: (Int) -> Void

    init(view: UIView, ad: NetworkAd, onImpression: @escaping () -> Void, onViewable: @escaping (Int) -> Void) {
        self.view = view
        self.model = QuearnViewability(area: ad.viewable.area, needMs: ad.viewable.ms)
        self.onImpression = onImpression
        self.onViewable = onViewable
    }

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        tick()
    }

    func stop() { timer?.invalidate(); timer = nil }

    private func tick() {
        guard let v = view else { return stop() }
        let t = ProcessInfo.processInfo.systemUptime
        let fire = model.update(fraction: Self.visibleFraction(v), at: t, inForeground: QuearnUI.appActive && v.window != nil)
        switch fire {
        case .none: break
        case .impression: onImpression()
        case .viewable(let ms): onViewable(ms)
        case .both(let ms): onImpression(); onViewable(ms)
        }
        if model.viewable { stop() }
    }

    static func visibleFraction(_ v: UIView) -> Double {
        guard let window = v.window, !v.isHidden, v.alpha > 0.01, v.bounds.width > 0, v.bounds.height > 0 else { return 0 }
        var rect = v.convert(v.bounds, to: window)
        // Clip by every ancestor that clips (scroll views, cards).
        var p = v.superview
        while let s = p, s !== window {
            if s.isHidden || s.alpha < 0.01 { return 0 }
            if s.clipsToBounds { rect = rect.intersection(s.convert(s.bounds, to: window)) }
            p = s.superview
        }
        rect = rect.intersection(window.bounds)
        if rect.isNull || rect.isEmpty { return 0 }
        let screen = window.bounds.size
        return QuearnViewability.fraction(adWidth: Double(v.bounds.width), adHeight: Double(v.bounds.height),
                                          visibleWidth: Double(rect.width), visibleHeight: Double(rect.height),
                                          screenWidth: Double(screen.width), screenHeight: Double(screen.height))
    }
}

/// Takes the shared audio session while a full-screen ad is up, and gives it back.
final class QuearnAudio {
    private var category: AVAudioSession.Category?
    private var mode: AVAudioSession.Mode?
    private var options: AVAudioSession.CategoryOptions?

    func take() {
        let s = AVAudioSession.sharedInstance()
        category = s.category; mode = s.mode; options = s.categoryOptions
        try? s.setCategory(.playback, mode: .moviePlayback, options: [])
        try? s.setActive(true)
    }

    func giveBack() {
        let s = AVAudioSession.sharedInstance()
        if let c = category, let m = mode, let o = options { try? s.setCategory(c, mode: m, options: o) }
        try? s.setActive(false, options: .notifyOthersOnDeactivation)
    }
}
#endif
