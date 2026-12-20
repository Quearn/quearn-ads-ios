#if canImport(UIKit)
import UIKit
import AVFoundation
import SafariServices
#if canImport(QuearnAdsCore)
import QuearnAdsCore
#endif

/// The full-screen player for interstitials and rewarded ads.
final class FullScreenViewController: UIViewController {
    private let ad: NetworkAd
    private let rewarded: Bool
    private let onShown: () -> Void
    private let onClicked: () -> Void
    private let onReward: (QuearnReward) -> Void
    private let onDismissed: () -> Void

    private let picture = UIImageView()
    private var player: AVPlayer?
    private var playerLayer: AVPlayerLayer?
    private let closeButton = UIButton(type: .system)
    private let status = UILabel()
    private let soundButton = UIButton(type: .system)
    private let adChip = QuearnUI.chip("Ad", size: 11)
    private let about = QuearnUI.link("Ads by Quearn", size: 11)
    private let headline = UILabel()
    private let cta = UIButton(type: .system)
    private var timer: Timer?
    private var monitor: QuearnViewMonitor?
    private var shownAt: TimeInterval = 0
    private var playedMs = 0
    private var lastTick: TimeInterval = 0
    private var paused = false
    private var rewardSent = false
    private var rewardGranted = false
    private var finished = false
    private let audio = QuearnAudio()

    init(ad: NetworkAd, rewarded: Bool, onShown: @escaping () -> Void, onClicked: @escaping () -> Void,
         onReward: @escaping (QuearnReward) -> Void, onDismissed: @escaping () -> Void) {
        self.ad = ad; self.rewarded = rewarded; self.onShown = onShown; self.onClicked = onClicked
        self.onReward = onReward; self.onDismissed = onDismissed
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .all }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        picture.contentMode = .scaleAspectFit
        picture.isUserInteractionEnabled = true
        picture.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapAd)))
        view.addSubview(picture)
        QuearnImages.shared.load(ad.imageURL) { [weak self] img in self?.picture.image = img }

        if let v = ad.videoURL, !QuearnConfig.shared.reduceMotion || rewarded {
            let p = AVPlayer(url: v); p.isMuted = true
            let layer = AVPlayerLayer(player: p); layer.videoGravity = .resizeAspect
            view.layer.addSublayer(layer)
            player = p; playerLayer = layer
            NotificationCenter.default.addObserver(self, selector: #selector(videoEnded), name: .AVPlayerItemDidPlayToEndTime, object: p.currentItem)
            soundButton.setTitle("Sound", for: .normal)
            soundButton.addTarget(self, action: #selector(toggleSound), for: .touchUpInside)
            soundButton.tintColor = .white
            view.addSubview(soundButton)
        }

        headline.text = ad.headline; headline.textColor = .white; headline.numberOfLines = 2
        headline.font = .systemFont(ofSize: 16, weight: .semibold)
        cta.setTitle(ad.cta.isEmpty ? "Learn more" : ad.cta, for: .normal)
        cta.setTitleColor(.white, for: .normal); cta.backgroundColor = UIColor(red: 0.106, green: 0.424, blue: 0.702, alpha: 1)
        cta.layer.cornerRadius = 8; cta.contentEdgeInsets = UIEdgeInsets(top: 8, left: 18, bottom: 8, right: 18)
        cta.titleLabel?.font = .systemFont(ofSize: 15, weight: .bold)
        cta.addTarget(self, action: #selector(tapAd), for: .touchUpInside)
        status.textColor = .white; status.font = .systemFont(ofSize: 13, weight: .semibold)
        status.backgroundColor = UIColor.black.withAlphaComponent(0.55); status.textAlignment = .center
        status.layer.cornerRadius = 12; status.layer.masksToBounds = true
        closeButton.setTitle("✕", for: .normal)
        closeButton.titleLabel?.font = .systemFont(ofSize: 20, weight: .bold)
        closeButton.setTitleColor(.white, for: .normal)
        closeButton.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        closeButton.layer.cornerRadius = 18
        closeButton.accessibilityLabel = "Close ad"
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        closeButton.isHidden = !rewarded    // interstitials: after 5 s; rewarded: always there, asks before leaving early
        about.addTarget(self, action: #selector(aboutTapped), for: .touchUpInside)
        [headline, cta, status, closeButton, adChip, about].forEach { view.addSubview($0) }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds, safe = view.safeAreaInsets
        let barH: CGFloat = 96
        let area = CGRect(x: 0, y: safe.top, width: b.width, height: b.height - safe.top - safe.bottom - barH)
        picture.frame = area; playerLayer?.frame = area
        let ctaS = cta.sizeThatFits(CGSize(width: 220, height: 44))
        cta.frame = CGRect(x: b.width - ctaS.width - 16, y: area.maxY + (barH - ctaS.height) / 2, width: ctaS.width, height: ctaS.height)
        headline.frame = CGRect(x: 16, y: area.maxY + 8, width: cta.frame.minX - 32, height: barH - 16)
        closeButton.frame = CGRect(x: b.width - 52, y: safe.top + 10, width: 36, height: 36)
        status.frame = CGRect(x: b.width - 52 - 112, y: safe.top + 10, width: 104, height: 36)
        soundButton.frame = CGRect(x: 12, y: area.maxY - 40, width: 70, height: 32)
        let a = adChip.intrinsicContentSize
        adChip.frame = CGRect(x: 12, y: safe.top + 14, width: a.width, height: a.height)
        let ab = about.sizeThatFits(CGSize(width: 200, height: 24))
        about.frame = CGRect(x: 12, y: adChip.frame.maxY + 6, width: ab.width, height: ab.height)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard shownAt == 0 else { return }
        shownAt = ProcessInfo.processInfo.systemUptime
        lastTick = shownAt
        audio.take()
        player?.play()
        QuearnEvents.shared.impression(ad)
        let m = QuearnViewMonitor(view: picture, ad: ad, onImpression: {}, onViewable: { [ad] ms in QuearnEvents.shared.viewable(ad, ms: ms) })
        monitor = m; m.start()
        onShown()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        tick()
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = now - lastTick
        lastTick = now
        let playing = !paused && QuearnUI.appActive && (player == nil || (player?.rate ?? 0) > 0)
        if playing { playedMs += Int(dt * 1000) }
        let shownSec = now - shownAt
        if !rewarded {
            let left = max(0, 5 - Int(shownSec))
            closeButton.isHidden = left > 0
            status.isHidden = left == 0
            status.text = "Close in \(left)"
        } else if !rewardGranted {
            let need = ad.reward?.seconds ?? 5
            status.text = "Reward in \(max(0, need - playedMs / 1000))"
            if playedMs >= need * 1000 && !rewardSent { sendReward() }
        } else {
            status.isHidden = true
        }
    }

    private func sendReward() {
        rewardSent = true
        let played = playedMs
        let reward = QuearnReward(amount: ad.reward?.amount ?? 1, label: ad.reward?.label ?? "")
        Task {
            // Grant only when the answer says rewarded: true.
            let ok = await QuearnEvents.shared.reward(ad, playedMs: played)
            await MainActor.run {
                guard ok else { self.status.text = "No reward"; return }
                self.rewardGranted = true
                self.status.isHidden = true
                self.onReward(reward)
            }
        }
    }

    @objc private func videoEnded() { player?.seek(to: .zero); player?.play() }
    @objc private func toggleSound() {
        guard let p = player else { return }
        p.isMuted.toggle()
        soundButton.setTitle(p.isMuted ? "Sound" : "Mute", for: .normal)
    }

    @objc private func tapAd() {
        paused = true; player?.pause()
        onClicked()
        QuearnClicks.open(ad, from: self) { [weak self] in
            self?.paused = false; self?.player?.play()
        }
    }

    @objc private func aboutTapped() { QuearnClicks.about(ad, from: self) }

    @objc private func closeTapped() {
        if rewarded && !rewardGranted {
            paused = true; player?.pause()
            let alert = UIAlertController(title: "Leave without your reward?", message: "Watch a little longer to earn it.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Keep watching", style: .cancel) { [weak self] _ in self?.paused = false; self?.player?.play() })
            alert.addAction(UIAlertAction(title: "Leave", style: .destructive) { [weak self] _ in self?.finish() })
            present(alert, animated: !QuearnConfig.shared.reduceMotion)
        } else {
            finish()
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        timer?.invalidate(); monitor?.stop(); player?.pause()
        NotificationCenter.default.removeObserver(self)
        audio.giveBack()
        dismiss(animated: !QuearnConfig.shared.reduceMotion) { [onDismissed] in onDismissed() }
    }
}
#endif
