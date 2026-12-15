import Foundation
import UIKit
import MediaPlayer
import CoreImage

// 잠금 화면 앨범 그림에 정보 얹기 (부속 앱 없이).
// 원래 앨범 그림 아래쪽에 반투명 유리 띠를 그려 넣음: 목록·순서, 곡 음량 모양(들은 부분은 진하게), 이전·다음 곡.
// 화면(웹)이 곡이 바뀔 때·상태가 바뀔 때 'live' 로 알려 줌. 아이폰이 작은 크기를 달라고 하면 원래 그림을 줌.
final class LiveCard {
    static let shared = LiveCard()
    var onChange: (() -> Void)?
    private var info: [String: Any] = [:]
    private var wave: [UInt8] = []
    private var base: UIImage?
    private var prevImg: UIImage?, nextImg: UIImage?
    private var imgCache: [String: UIImage] = [:]
    private var ver = 0
    private var cachedKey = ""
    private var cachedArt: MPMediaItemArtwork?
    private var lastRender = Date.distantPast
    private var seq = 0
    private let session = URLSession(configuration: .ephemeral)
    private let ci = CIContext(options: [.useSoftwareRenderer: false])

    func update(_ d: [String: Any]) {
        if d["off"] as? Bool == true { info = [:]; ver += 1; onChange?(); return }
        info = d
        seq += 1
        let my = seq
        let prev = d["prev"] as? [String: Any] ?? [:], next = d["next"] as? [String: Any] ?? [:]
        image(prev["img"] as? String ?? "") { p in
            self.image(next["img"] as? String ?? "") { n in
                guard my == self.seq else { return }
                self.prevImg = p; self.nextImg = n
                self.ver += 1
                self.onChange?()
            }
        }
    }

    func setWave(_ w: [UInt8]) { wave = w; ver += 1; onChange?() }
    func setBase(_ img: UIImage?) { base = img; ver += 1 }

    private func image(_ path: String, _ done: @escaping (UIImage?) -> Void) {
        if path.isEmpty { return done(nil) }
        if let i = imgCache[path] { return done(i) }
        let full = path.hasPrefix("/") ? Engine.base.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + path : path
        guard let u = URL(string: full) else { return done(nil) }
        session.dataTask(with: u) { [weak self] data, _, _ in
            let img = data.flatMap { UIImage(data: $0) }
            DispatchQueue.main.async {
                if let img { if (self?.imgCache.count ?? 0) > 40 { self?.imgCache.removeAll() }; self?.imgCache[path] = img }
                done(img)
            }
        }.resume()
    }

    // 잠금 화면에 넘길 그림. 들은 부분이 한 칸 늘 때만, 그것도 10초에 한 번까지만 다시 그림 (깜빡임 줄이기)
    func artwork(progress p: Double) -> MPMediaItemArtwork? {
        guard let base else { return nil }
        let bars = info.isEmpty ? -1 : Int(max(0, min(1, p)) * 40)
        let key = "\(ver)-\(bars)"
        if key == cachedKey, let a = cachedArt { return a }
        if cachedKey.hasPrefix("\(ver)-"), Date().timeIntervalSince(lastRender) < 10, let a = cachedArt { return a }
        let img = info.isEmpty ? base : compose(base, p)
        cachedArt = MPMediaItemArtwork(boundsSize: img.size) { sz in sz.width < 220 ? base : img }
        cachedKey = key; lastRender = Date()
        return cachedArt
    }

    private func color(_ hex: String?, _ def: UInt32) -> UIColor {
        var h = (hex ?? "").trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h.removeFirst() }
        var v: UInt64 = UInt64(def)
        if h.count == 6 { Scanner(string: h).scanHexInt64(&v) }
        return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    private func compose(_ src: UIImage, _ p: Double) -> UIImage {
        let S: CGFloat = 800
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        let r = UIGraphicsImageRenderer(size: CGSize(width: S, height: S), format: fmt)
        // 1) 원래 그림 (가득 채우기)
        let art = r.image { _ in
            UIColor.black.setFill(); UIRectFill(CGRect(x: 0, y: 0, width: S, height: S))
            let k = max(S / src.size.width, S / src.size.height), w = src.size.width * k, h = src.size.height * k
            src.draw(in: CGRect(x: (S - w) / 2, y: (S - h) / 2, width: w, height: h))
        }
        let band = CGRect(x: 32, y: S - 32 - 300, width: S - 64, height: 300)
        // 2) 띠 자리를 흐리게 (유리)
        var blurred: UIImage?
        if let cg = art.cgImage {
            let input = CIImage(cgImage: cg).clampedToExtent()
            if let f = CIFilter(name: "CIGaussianBlur") {
                f.setValue(input, forKey: kCIInputImageKey); f.setValue(22, forKey: kCIInputRadiusKey)
                if let out = f.outputImage, let c = ci.createCGImage(out, from: CGRect(x: 0, y: 0, width: S, height: S)) { blurred = UIImage(cgImage: c) }
            }
        }
        let c1 = color(info["c1"] as? String, 0x9BE7FF), c2 = color(info["c2"] as? String, 0xC3A8FF)
        return r.image { ctx in
            let g = ctx.cgContext
            art.draw(at: .zero)
            let path = UIBezierPath(roundedRect: band, cornerRadius: 40)
            g.saveGState(); path.addClip()
            blurred?.draw(at: .zero)
            UIColor(white: 1, alpha: 0.14).setFill(); UIRectFillUsingBlendMode(band, .normal)
            UIColor(white: 0, alpha: 0.18).setFill(); UIRectFillUsingBlendMode(band, .normal)
            g.restoreGState()
            UIColor(white: 1, alpha: 0.35).setStroke(); path.lineWidth = 2; path.stroke()
            let shadow = NSShadow(); shadow.shadowColor = UIColor(white: 0, alpha: 0.45); shadow.shadowBlurRadius = 4; shadow.shadowOffset = CGSize(width: 0, height: 1)
            func text(_ s: String, _ rect: CGRect, _ size: CGFloat, _ weight: UIFont.Weight, _ alpha: CGFloat, right: Bool = false) {
                let ps = NSMutableParagraphStyle(); ps.lineBreakMode = .byTruncatingTail; ps.alignment = right ? .right : .left
                (s as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                    attributes: [.font: UIFont.systemFont(ofSize: size, weight: weight), .foregroundColor: UIColor(white: 1, alpha: alpha), .paragraphStyle: ps, .shadow: shadow], context: nil)
            }
            let x0 = band.minX + 30, x1 = band.maxX - 30
            // 목록 · 순서
            let pos = "\(info["pos"] as? Int ?? 0) / \(info["total"] as? Int ?? 0)"
            let pf = UIFont.systemFont(ofSize: 26, weight: .bold)
            let pw = (pos as NSString).size(withAttributes: [.font: pf]).width + 30
            let chip = CGRect(x: x1 - pw, y: band.minY + 24, width: pw, height: 40)
            UIColor(white: 1, alpha: 0.2).setFill(); UIBezierPath(roundedRect: chip, cornerRadius: 20).fill()
            text(pos, chip.insetBy(dx: 15, dy: 5), 26, .bold, 1)
            text(info["list"] as? String ?? "", CGRect(x: x0, y: band.minY + 28, width: chip.minX - x0 - 14, height: 34), 25, .medium, 0.88)
            // 곡 음량 모양 (들은 부분은 진하게)
            let N = 40, gap: CGFloat = 5, gy = band.minY + 82, gh: CGFloat = 74
            let bw = (x1 - x0 - gap * CGFloat(N - 1)) / CGFloat(N), played = Int(max(0, min(1, p)) * Double(N))
            for i in 0..<N {
                let v = CGFloat(wave.isEmpty ? 15 : Int(wave[min(i, wave.count - 1)])) / 100
                let h = max(6, v * gh), rr = CGRect(x: x0 + CGFloat(i) * (bw + gap), y: gy + gh - h, width: bw, height: h)
                let t = CGFloat(i) / CGFloat(N - 1)
                var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0, r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
                c1.getRed(&r1, green: &g1, blue: &b1, alpha: &a1); c2.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
                UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: i < played ? 1 : 0.35).setFill()
                UIBezierPath(roundedRect: rr, cornerRadius: bw / 2).fill()
            }
            // 구분선
            UIColor(white: 1, alpha: 0.22).setFill(); UIRectFill(CGRect(x: x0, y: band.minY + 172, width: x1 - x0, height: 1.5))
            // 이전 곡 · 다음 곡
            let prev = info["prev"] as? [String: Any] ?? [:], next = info["next"] as? [String: Any] ?? [:]
            let cw = (x1 - x0 - 24) / 2
            func cell(_ x: CGFloat, _ label: String, _ d: [String: Any], _ img: UIImage?) {
                let y = band.minY + 192, th: CGFloat = 76
                let tr = CGRect(x: x, y: y, width: th, height: th), tp = UIBezierPath(roundedRect: tr, cornerRadius: 16)
                g.saveGState(); tp.addClip()
                if let img { let k = max(th / img.size.width, th / img.size.height); img.draw(in: CGRect(x: x + (th - img.size.width * k) / 2, y: y + (th - img.size.height * k) / 2, width: img.size.width * k, height: img.size.height * k)) }
                else { UIColor(white: 1, alpha: 0.15).setFill(); UIRectFill(tr) }
                g.restoreGState()
                let tx = x + th + 14, tw = cw - th - 14
                text(label, CGRect(x: tx, y: y - 2, width: tw, height: 26), 19, .regular, 0.65)
                text((d["t"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "—", CGRect(x: tx, y: y + 22, width: tw, height: 32), 25, .semibold, 1)
                text(d["a"] as? String ?? "", CGRect(x: tx, y: y + 52, width: tw, height: 28), 20, .regular, 0.72)
            }
            cell(x0, "이전 곡", prev, prevImg)
            cell(x0 + cw + 24, "다음 곡", next, nextImg)
        }
    }
}
