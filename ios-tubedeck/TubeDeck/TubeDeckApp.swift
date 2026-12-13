import SwiftUI
import AVFoundation

// TubeDeck for iOS · © octopusy
// 엔진(PC·안드로이드판과 같은 Go 코드, libtubedeck.a)을 앱 안에서 돌리고, 그 화면(127.0.0.1)을 WKWebView 로 보여 줌.
@main
struct TubeDeckApp: App {
    init() {
        // 무음 스위치를 켜도 소리가 나고, 다른 앱으로 가도 소리가 이어지게 (Info.plist 의 UIBackgroundModes: audio)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        Engine.start()
    }

    var body: some Scene {
        WindowGroup {
            WebScreen()
                .background(Color.black.ignoresSafeArea())
                .preferredColorScheme(.dark)
        }
    }
}

enum Engine {
    static var base: URL { URL(string: "http://127.0.0.1:\(Int(TubeDeckPort()))/")! }

    static func start() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TubeDeck", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        dir.path.withCString { TubeDeckStart(UnsafeMutablePointer(mutating: $0)) }
    }

    /// 엔진이 화면을 줄 수 있을 때까지 기다림 (최대 약 20초)
    static func waitReady(tries: Int = 80, _ done: @escaping (Bool) -> Void) {
        var req = URLRequest(url: base, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 1)
        req.httpMethod = "HEAD"
        URLSession.shared.dataTask(with: req) { _, resp, _ in
            if let h = resp as? HTTPURLResponse, h.statusCode < 500 {
                DispatchQueue.main.async { done(true) }
            } else if tries <= 0 {
                DispatchQueue.main.async { done(false) }
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { waitReady(tries: tries - 1, done) }
            }
        }.resume()
    }
}
