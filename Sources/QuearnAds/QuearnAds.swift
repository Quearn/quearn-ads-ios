#if canImport(UIKit)
import UIKit
#if canImport(QuearnAdsCore)
@_exported import QuearnAdsCore
#endif

/// Entry point of the kit. Call `QuearnAds.start()` once, early (for example in `application(_:didFinishLaunching…)`).
public enum QuearnAds {
    /// Posted (main thread) when a full-screen ad is about to appear and when it has gone: pause and resume your own
    /// game audio and timers on these. The kit also takes the shared audio session while the ad is up.
    public static let willPresentNotification = Notification.Name("QuearnAdsWillPresentFullScreen")
    public static let didDismissNotification = Notification.Name("QuearnAdsDidDismissFullScreen")

    /// Reads `QuearnPublisherID` from Info.plist.
    public static func start() {
        let id = (Bundle.main.object(forInfoDictionaryKey: "QuearnPublisherID") as? String) ?? ""
        start(publisherId: id)
    }

    public static func start(publisherId: String) {
        let c = QuearnConfig.shared
        let id = publisherId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !id.hasPrefix("qpub-") {
            NSLog("[QuearnAds] No valid publisher ID. Add QuearnPublisherID (qpub-…) to Info.plist or call start(publisherId:).")
        }
        c.publisherId = id
        c.userAgentOverride = QuearnUserAgent.current(device: UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone")
        started = true
    }

    static var started = false

    /// Test ads. On in debug builds (`#if DEBUG`) by default; set it to override.
    public static var testMode: Bool {
        get { QuearnConfig.shared.testMode }
        set { QuearnConfig.shared.testMode = newValue }
    }
    /// Kit's own "Reduce motion" switch: no video autoplay in banners, no fades. The device setting is never read.
    public static var reduceMotion: Bool {
        get { QuearnConfig.shared.reduceMotion }
        set { QuearnConfig.shared.reduceMotion = newValue }
    }
    /// Apps for children: no viewer id is kept.
    public static var childDirected: Bool {
        get { QuearnConfig.shared.childDirected }
        set { QuearnConfig.shared.childDirected = newValue }
    }
    /// Tell the kit what your own consent screen decided. IAB TCF / US privacy strings in UserDefaults are read automatically.
    public static var consent: QuearnConsentOverride? {
        get { QuearnConfig.shared.consent }
        set { QuearnConfig.shared.consent = newValue }
    }

    static func ensureStarted() throws {
        if !started { start() }
        if QuearnConfig.shared.publisherId?.hasPrefix("qpub-") != true { throw QuearnAdError.notStarted }
    }
}

// MARK: - Helpers shared by the views

enum QuearnUI {
    static func topViewController(from base: UIViewController? = nil) -> UIViewController? {
        var vc = base ?? UIApplication.shared.connectedScenesKeyWindow?.rootViewController
        while let p = vc?.presentedViewController, !p.isBeingDismissed { vc = p }
        return vc
    }

    static var appActive: Bool { UIApplication.shared.applicationState == .active }

    static func link(_ title: String, size: CGFloat) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: size, weight: .medium)
        b.setTitleColor(.white, for: .normal)
        b.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        b.layer.cornerRadius = 3
        b.contentEdgeInsets = UIEdgeInsets(top: 1, left: 4, bottom: 1, right: 4)
        return b
    }

    static func chip(_ title: String, size: CGFloat) -> UILabel {
        let l = PaddedLabel()
        l.text = title
        l.font = .systemFont(ofSize: size, weight: .bold)
        l.textColor = .white
        l.backgroundColor = UIColor(red: 0.2, green: 0.2, blue: 0.22, alpha: 0.85)
        l.layer.cornerRadius = 3
        l.layer.masksToBounds = true
        return l
    }
}

final class PaddedLabel: UILabel {
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: UIEdgeInsets(top: 1, left: 4, bottom: 1, right: 4))) }
    override var intrinsicContentSize: CGSize { let s = super.intrinsicContentSize; return CGSize(width: s.width + 8, height: s.height + 2) }
}

extension UIApplication {
    var connectedScenesKeyWindow: UIWindow? {
        if #available(iOS 13.0, *) {
            return connectedScenes.compactMap { $0 as? UIWindowScene }.filter { $0.activationState == .foregroundActive }
                .flatMap { $0.windows }.first(where: { $0.isKeyWindow }) ?? windows.first(where: { $0.isKeyWindow })
        }
        return keyWindow
    }
}
#endif
