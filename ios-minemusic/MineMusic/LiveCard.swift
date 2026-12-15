import Foundation
import UIKit
#if canImport(ActivityKit)
import ActivityKit
#endif

// 잠금 화면 카드(실시간 현황) 관리. 화면(웹)이 곡이 바뀔 때·상태가 바뀔 때 'live' 로 알려 줌.
// - 시작은 앱이 앞에 있을 때만 됨(아이폰 규칙) → 재생 중인데 카드가 없으면 앱으로 돌아올 때 다시 시도
// - 멈춘 채 30분이 지나면 카드를 닫음
final class LiveCard {
    static let shared = LiveCard()
    private var last: [String: Any] = [:]
    private var wave: [UInt8] = []
    private var imgCache: [String: Data] = [:]
    private var endTimer: Timer?
    private var seq = 0
    private let session = URLSession(configuration: .ephemeral)

    init() {
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, !self.last.isEmpty else { return }
            self.push()
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.endAll(wait: true)
        }
    }

    func update(_ d: [String: Any]) {
        if d["off"] as? Bool == true { last = [:]; endAll(wait: false); return }
        last = d
        push()
    }

    func setWave(_ w: [UInt8]) {
        wave = w
        if !last.isEmpty { push() }
    }

    // 작은 앨범 그림: 엔진 주소에서 받아 36px JPEG 로 (카드 내용은 4KB 안쪽이어야 함)
    private func thumb(_ path: String, _ done: @escaping (Data?) -> Void) {
        if path.isEmpty { return done(nil) }
        if let d = imgCache[path] { return done(d) }
        let full = path.hasPrefix("/") ? Engine.base.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + path : path
        guard let u = URL(string: full) else { return done(nil) }
        session.dataTask(with: u) { [weak self] data, _, _ in
            var out: Data?
            if let data, let img = UIImage(data: data) {
                let side: CGFloat = 36
                let r = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
                let small = r.image { _ in
                    let s = max(side / img.size.width, side / img.size.height)
                    let w = img.size.width * s, h = img.size.height * s
                    img.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
                }
                out = small.jpegData(compressionQuality: 0.5)
            }
            DispatchQueue.main.async {
                if let out { self?.imgCache[path] = out; if (self?.imgCache.count ?? 0) > 40 { self?.imgCache.removeAll() } }
                done(out)
            }
        }.resume()
    }

    private func push() {
        guard #available(iOS 16.2, *) else { return }
        let d = last
        seq += 1
        let my = seq
        let prev = d["prev"] as? [String: Any] ?? [:], next = d["next"] as? [String: Any] ?? [:]
        thumb(prev["img"] as? String ?? "") { pImg in
            self.thumb(next["img"] as? String ?? "") { nImg in
                guard my == self.seq else { return }
                let st = MMActivityAttributes.ContentState(
                    list: d["list"] as? String ?? "", pos: d["pos"] as? Int ?? 0, total: d["total"] as? Int ?? 0, cur: d["cur"] as? String ?? "",
                    prevT: prev["t"] as? String ?? "", prevA: prev["a"] as? String ?? "", prevImg: pImg,
                    nextT: next["t"] as? String ?? "", nextA: next["a"] as? String ?? "", nextImg: nImg,
                    wave: self.wave, c1: d["c1"] as? String ?? "#9be7ff", c2: d["c2"] as? String ?? "#c3a8ff",
                    tags: d["tags"] as? [String] ?? [], playing: d["playing"] as? Bool ?? false)
                self.apply(st)
            }
        }
    }

    @available(iOS 16.2, *)
    private func apply(_ st: MMActivityAttributes.ContentState) {
        endTimer?.invalidate(); endTimer = nil
        if !st.playing { // 멈춘 채 30분이 지나면 닫음
            endTimer = Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: false) { [weak self] _ in self?.endAll(wait: false) }
        }
        let content = ActivityContent(state: st, staleDate: nil)
        if let a = Activity<MMActivityAttributes>.activities.first {
            Task { await a.update(content) }
            return
        }
        guard st.playing, ActivityAuthorizationInfo().areActivitiesEnabled, UIApplication.shared.applicationState == .active else { return }
        _ = try? Activity.request(attributes: MMActivityAttributes(), content: content, pushType: nil)
    }

    func endAll(wait: Bool) {
        endTimer?.invalidate(); endTimer = nil
        guard #available(iOS 16.2, *) else { return }
        let sem = DispatchSemaphore(value: 0)
        let list = Activity<MMActivityAttributes>.activities
        if list.isEmpty { return }
        Task.detached {
            for a in list { await a.end(nil, dismissalPolicy: .immediate) }
            sem.signal()
        }
        if wait { _ = sem.wait(timeout: .now() + 1.5) }
    }
}
