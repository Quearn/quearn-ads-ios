#if canImport(UIKit)
import UIKit
import AVFoundation
#if canImport(QuearnAdsCore)
import QuearnAdsCore
#endif

/// Draws one ad inside a rectangle: a picture, a muted video with its poster, or a native layout. Always shows the
/// "Ad" label and an "Ads by Quearn" link. Text is plain (labels never interpret markup).
final class AdContentView: UIView {
    private(set) var ad: NetworkAd?
    var onTap: (() -> Void)?
    var onAbout: (() -> Void)?
    var onDrawn: (() -> Void)?

    private let picture = UIImageView()
    private let logo = UIImageView()
    private let headline = UILabel()
    private let bodyLabel = UILabel()
    private let cta = UIButton(type: .system)
    private let adChip = QuearnUI.chip("Ad", size: 9)
    private let about = QuearnUI.link("Ads by Quearn", size: 9)
    private var playerLayer: AVPlayerLayer?
    private var player: AVPlayer?
    private var drawnOnce = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 0.96, alpha: 1)
        clipsToBounds = true
        picture.contentMode = .scaleAspectFit
        picture.clipsToBounds = true
        logo.contentMode = .scaleAspectFill; logo.clipsToBounds = true; logo.layer.cornerRadius = 6
        headline.font = .systemFont(ofSize: 14, weight: .semibold); headline.numberOfLines = 2; headline.textColor = .black
        bodyLabel.font = .systemFont(ofSize: 12); bodyLabel.numberOfLines = 2; bodyLabel.textColor = UIColor(white: 0.3, alpha: 1)
        cta.titleLabel?.font = .systemFont(ofSize: 12, weight: .bold)
        cta.setTitleColor(.white, for: .normal); cta.backgroundColor = UIColor(red: 0.106, green: 0.424, blue: 0.702, alpha: 1)
        cta.layer.cornerRadius = 6; cta.contentEdgeInsets = UIEdgeInsets(top: 4, left: 10, bottom: 4, right: 10)
        cta.isUserInteractionEnabled = false   // the whole ad is the tap target
        [picture, logo, headline, bodyLabel, cta, adChip, about].forEach { addSubview($0) }
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        about.addTarget(self, action: #selector(aboutTapped), for: .touchUpInside)
        isAccessibilityElement = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func tapped() { onTap?() }
    @objc private func aboutTapped() { onAbout?() }

    func show(_ ad: NetworkAd) {
        self.ad = ad
        let native = ad.format == "native" || ad.format == "anchor"
        headline.text = ad.headline; bodyLabel.text = ad.body
        cta.setTitle(ad.cta.isEmpty ? "Learn more" : ad.cta, for: .normal)
        accessibilityLabel = "Advertisement: \(ad.headline)"
        picture.isHidden = native && ad.imageURL == nil
        [logo, headline, bodyLabel, cta].forEach { $0.isHidden = !native }
        bodyLabel.isHidden = !native || ad.body.isEmpty
        picture.contentMode = native ? .scaleAspectFill : .scaleAspectFit
        QuearnImages.shared.load(ad.imageURL) { [weak self] img in
            guard let self = self else { return }
            self.picture.image = img
            self.markDrawn(ad, ready: img != nil || self.player != nil || native)
        }
        if native, let l = ad.advertiser.logo.flatMap({ QuearnWire.webURL($0) }) {
            QuearnImages.shared.load(l) { [weak self] img in self?.logo.image = img }
        }
        if ad.isVideo, !native, let v = ad.videoURL, !QuearnConfig.shared.reduceMotion {
            let p = AVPlayer(url: v); p.isMuted = true; p.actionAtItemEnd = .none
            let layer = AVPlayerLayer(player: p); layer.videoGravity = .resizeAspect
            self.layer.insertSublayer(layer, above: picture.layer)
            playerLayer = layer; player = p
            NotificationCenter.default.addObserver(self, selector: #selector(videoEnded), name: .AVPlayerItemDidPlayToEndTime, object: p.currentItem)
        }
        setNeedsLayout()
    }

    @objc private func videoEnded() { player?.seek(to: .zero); player?.play() }

    private func markDrawn(_ ad: NetworkAd, ready: Bool) {
        guard ready, !drawnOnce else { return }
        drawnOnce = true
        onDrawn?()
    }

    /// Plays only while the ad is on screen (the owner calls this from its visibility checks).
    func setPlaying(_ on: Bool) {
        guard let p = player else { return }
        if on { p.play() } else { p.pause() }
    }

    func stop() {
        player?.pause(); player = nil
        playerLayer?.removeFromSuperlayer(); playerLayer = nil
        NotificationCenter.default.removeObserver(self)
    }

    deinit { stop() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        let native = !headline.isHidden
        if native {
            let pad: CGFloat = 8
            let h = b.height
            let ctaSize = cta.sizeThatFits(CGSize(width: 140, height: 30))
            if h <= 110 {
                // Slim bar: logo or picture, text, button.
                let side = min(h - pad * 2, 64)
                let img = logo.image != nil ? logo : picture
                logo.frame = CGRect(x: pad, y: (h - side) / 2, width: side, height: side)
                picture.frame = logo.frame; picture.layer.cornerRadius = 6
                img.isHidden = false; (img === logo ? picture : logo).isHidden = true
                cta.frame = CGRect(x: b.width - ctaSize.width - pad, y: (h - ctaSize.height) / 2, width: ctaSize.width, height: ctaSize.height)
                let x = logo.frame.maxX + pad
                let w = max(0, cta.frame.minX - pad - x)
                let hh = headline.sizeThatFits(CGSize(width: w, height: h)).height
                headline.frame = CGRect(x: x, y: max(2, (h - hh) / 2), width: w, height: min(hh, h - 4))
                bodyLabel.isHidden = true
            } else {
                // Card: picture on top, text under it.
                let picH = picture.isHidden ? 0 : b.height * 0.55
                picture.frame = CGRect(x: 0, y: 0, width: b.width, height: picH)
                logo.frame = CGRect(x: pad, y: picH + pad, width: 36, height: 36)
                let x = logo.frame.maxX + pad
                headline.frame = CGRect(x: x, y: picH + pad, width: b.width - x - pad, height: 36)
                bodyLabel.frame = CGRect(x: pad, y: logo.frame.maxY + 4, width: b.width - pad * 2, height: 34)
                cta.frame = CGRect(x: pad, y: b.height - ctaSize.height - pad, width: ctaSize.width, height: ctaSize.height)
            }
        } else {
            picture.frame = b
            playerLayer?.frame = b
        }
        let a = adChip.intrinsicContentSize
        adChip.frame = CGRect(x: 0, y: 0, width: a.width, height: a.height)
        let ab = about.sizeThatFits(CGSize(width: b.width, height: 20))
        about.frame = CGRect(x: b.width - ab.width, y: b.height - ab.height, width: ab.width, height: ab.height)
        bringSubviewToFront(adChip); bringSubviewToFront(about)
    }
}
#endif
