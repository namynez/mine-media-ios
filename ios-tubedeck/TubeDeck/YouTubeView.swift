import UIKit
import WebKit

// 브라우저 모드 (12-24 사용자, 아이폰): 영상은 유튜브 공식 플레이어로, 광고는 앱이 막음 (Brave 처럼).
//  ① 광고 주소 차단 규칙 (WKContentRuleList) ② 유튜브 화면 안에서 영상 정보의 광고 항목을 지우는 작은 스크립트
//  ③ 그래도 광고가 나오면 소리를 끄고 끝으로 넘기고 [건너뛰기]
// 퍼가기가 막힌 영상은 YwOverlay 가 m.youtube.com 영상 페이지를 플레이어 자리에 끼워 넣고 영상만 보이게 함.
enum AdBlock {
    private static var list: WKContentRuleList?
    private static var waiting: [(WKContentRuleList?) -> Void] = []

    static func prepare(_ done: @escaping (WKContentRuleList?) -> Void) {
        if let l = list { return done(l) }
        waiting.append(done)
        if waiting.count > 1 { return }
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "td-adblock-3", encodedContentRuleList: rules) { l, err in
            DispatchQueue.main.async {
                if let err { NSLog("TubeDeck 광고 차단 규칙 오류: \(err)") }
                list = l
                let w = waiting; waiting = []
                w.forEach { $0(l) }
            }
        }
    }

    static func install(_ ucc: WKUserContentController) {
        ucc.addUserScript(WKUserScript(source: scriptlet, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        prepare { l in if let l { ucc.add(l) } }
    }

    // 광고·광고 통계 주소 막기
    static let rules = #"""
    [
     {"trigger":{"url-filter":"^https?://([^/]+\\.)?doubleclick\\.net[:/]"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"^https?://([^/]+\\.)?googlesyndication\\.com[:/]"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"^https?://([^/]+\\.)?googleadservices\\.com[:/]"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"^https?://([^/]+\\.)?google\\.com/pagead/"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"^https?://([^/]+\\.)?youtube\\.com/pagead/"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"^https?://([^/]+\\.)?youtube\\.com/api/stats/ads"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"^https?://([^/]+\\.)?youtube\\.com/ptracking"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"^https?://([^/]+\\.)?youtube\\.com/get_midroll_"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"^https?://([^/]+\\.)?youtube\\.com/youtubei/v1/player/ad_break"},"action":{"type":"block"}},
     {"trigger":{"url-filter":".*","if-domain":["*youtube.com","*youtube-nocookie.com"]},
      "action":{"type":"css-display-none","selector":".ytp-ad-module, .video-ads, .ytp-ad-overlay-container, .ytp-ad-image-overlay, ytm-promoted-sparkles-web-renderer, ytm-companion-ad-renderer, ytm-promoted-video-renderer, ad-slot-renderer, ytm-ad-slot-renderer"}}
    ]
    """#

    // 유튜브 화면(공식 플레이어 iframe·m.youtube.com) 안에서만 동작
    static let scriptlet = #"""
    (function () {
      var h = location.hostname;
      if (!/(^|\.)youtube(-nocookie)?\.com$/.test(h) || window.__tdAB) return;
      window.__tdAB = 1;
      var KEYS = ['adPlacements', 'playerAds', 'adSlots', 'adBreakHeartbeatParams'];
      function strip(o, d) {
        if (!o || typeof o !== 'object' || d > 3) return;
        for (var i = 0; i < KEYS.length; i++) if (KEYS[i] in o) { try { delete o[KEYS[i]]; } catch (e) { } }
        if (Array.isArray(o)) { for (var j = 0; j < o.length && j < 8; j++) strip(o[j], d + 1); return; }
        if (o.playerResponse) strip(o.playerResponse, d + 1);
        if (o.response) strip(o.response, d + 1);
      }
      var jp = JSON.parse;
      JSON.parse = function () { var r = jp.apply(this, arguments); try { strip(r, 0); } catch (e) { } return r; };
      var rj = Response.prototype.json;
      Response.prototype.json = function () { return rj.apply(this, arguments).then(function (r) { try { strip(r, 0); } catch (e) { } return r; }); };
      var ipr;
      try { Object.defineProperty(window, 'ytInitialPlayerResponse', { configurable: true, get: function () { return ipr; }, set: function (v) { try { strip(v, 0); } catch (e) { } ipr = v; } }); } catch (e) { }
      // 작은 창(PIP): TubeDeck 이 부탁하면 (브라우저 모드). 아이폰이 막으면 [작은 창으로 보기] 단추를 잠깐 띄워 한 번 더 누르게
      function pipAsk(v) {
        if (document.getElementById('__tdpip')) return;
        var b = document.createElement('button'); b.id = '__tdpip'; b.textContent = '작은 창(PIP)으로 보기';
        b.style.cssText = 'position:fixed;left:50%;top:50%;transform:translate(-50%,-50%);z-index:2147483647;padding:12px 18px;border:0;border-radius:22px;background:rgba(0,0,0,.75);color:#fff;font:600 15px -apple-system,sans-serif';
        b.onclick = function (ev) { ev.stopPropagation(); try { v.removeAttribute('disablepictureinpicture'); v.webkitSetPresentationMode('picture-in-picture'); } catch (e) { } b.remove(); };
        (document.body || document.documentElement).appendChild(b);
        setTimeout(function () { b.remove(); }, 5000);
      }
      window.__tdPip = function () {
        var v = document.querySelector('video');
        if (!v || !v.webkitSetPresentationMode) return;
        var on = v.webkitPresentationMode === 'picture-in-picture';
        try { v.removeAttribute('disablepictureinpicture'); v.disablePictureInPicture = false; } catch (e) { } // 유튜브가 막아 둔 것
        try { v.webkitSetPresentationMode(on ? 'inline' : 'picture-in-picture'); } catch (e) { try { if (!on && v.requestPictureInPicture) v.requestPictureInPicture(); } catch (x) { } }
        if (!on) setTimeout(function () { if (v.webkitPresentationMode !== 'picture-in-picture') pipAsk(v); }, 700);
      };
      window.addEventListener('message', function (e) { var d = e.data; if (d && d.td === 'pip') window.__tdPip(); });
      // 그래도 광고가 나오면: 소리를 끄고 끝으로 넘기고 [건너뛰기]. 광고가 끝나면 소리를 되돌림
      setInterval(function () {
        var p = document.querySelector('.html5-video-player'); if (!p) return;
        var v = p.querySelector('video');
        if (p.classList.contains('ad-showing')) {
          if (v) { if (!p.__tdMuted && !v.muted) { p.__tdMuted = 1; v.muted = true; } if (isFinite(v.duration) && v.duration > 0) v.currentTime = v.duration; }
          var b = document.querySelector('.ytp-ad-skip-button, .ytp-skip-ad-button, .ytp-ad-skip-button-modern');
          if (b) b.click();
        } else if (p.__tdMuted && v) { p.__tdMuted = 0; v.muted = false; }
      }, 300);
    })();
    """#
}

/// 퍼가기가 막힌 영상: m.youtube.com 영상 페이지를 TubeDeck 플레이어 자리에 끼워 넣음 (영상만 보이게).
/// 웹 화면이 자리(pos)·명령(play·pause·seek·vol·rate)을 보내고, 이 화면의 재생 상태를 웹 화면에 __ywState 로 알려 줌.
final class YwOverlay: NSObject, WKNavigationDelegate, WKUIDelegate {
    private weak var host: WKWebView?
    private let clip = UIView()
    private var web: WKWebView?
    private var id = ""
    private var pending: [String] = [] // 페이지가 준비되기 전에 온 명령
    private var ready = false
    private var lastPos: (Double, Double, Double, Double, Bool, Double, Double)? // 화면을 만들기 전에 온 자리도 기억 (12-25: 먼저 온 자리가 버려져 검게만 보이던 것)

    init(host: WKWebView) {
        self.host = host
        super.init()
        clip.clipsToBounds = true
        clip.backgroundColor = .black
        clip.isHidden = true
        host.addSubview(clip)
    }

    // 웹 화면 → ['open', id, t] · ['pos', x, y, w, h, vis, top, vh] · ['close'] · ['play'] · ['pause'] · ['seek', t] · ['vol', v, muted] · ['rate', r]
    func handle(_ a: [Any]) {
        guard let cmd = a.first as? String else { return }
        let num: (Int) -> Double = { i in a.count > i ? ((a[i] as? NSNumber)?.doubleValue ?? 0) : 0 }
        switch cmd {
        case "open": open(a.count > 1 ? (a[1] as? String ?? "") : "", t: Int(num(2)))
        case "close": close()
        case "pos":
            let vis = a.count > 5 ? ((a[5] as? Bool) ?? ((a[5] as? NSNumber)?.boolValue ?? false)) : false
            place(x: num(1), y: num(2), w: num(3), h: num(4), vis: vis, top: num(6), vh: num(7))
        case "play": run("play", nil)
        case "pip": run("pip", nil)
        case "pause": run("pause", nil)
        case "seek": run("seek", "\(num(1))")
        case "rate": run("rate", "\(num(1))")
        case "vol": run("vol", "[\(num(1)),\(a.count > 2 && ((a[2] as? Bool) ?? false))]")
        case "full": // 전체보기인지 (화면 위 단추: ⛶ 또는 ⟳·✕)
            let on = a.count > 1 && ((a[1] as? Bool) ?? ((a[1] as? NSNumber)?.boolValue ?? false))
            run("full", on ? "true" : "false")
        default: break
        }
    }

    private func makeWeb() -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.allowsPictureInPictureMediaPlayback = true // 작은 창(PIP)도 (12-25 사용자)
        cfg.websiteDataStore = .default()
        cfg.applicationNameForUserAgent = "Version/18.0 Mobile/15E148 Safari/604.1"
        if #available(iOS 16.4, *) { cfg.preferences.isElementFullscreenEnabled = true }
        let ucc = WKUserContentController()
        AdBlock.install(ucc)
        ucc.addUserScript(WKUserScript(source: YwOverlay.pageJS, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        ucc.add(WeakHandler(self), name: "yw")
        cfg.userContentController = ucc
        let w = WKWebView(frame: .zero, configuration: cfg)
        w.isOpaque = false
        w.backgroundColor = .black
        w.scrollView.isScrollEnabled = false
        w.scrollView.bounces = false
        w.scrollView.contentInsetAdjustmentBehavior = .never
        w.navigationDelegate = self
        w.uiDelegate = self
        if #available(iOS 16.4, *) { w.isInspectable = true }
        clip.addSubview(w)
        return w
    }

    private func open(_ vid: String, t: Int) {
        guard vid.count == 11 else { return }
        let w = web ?? makeWeb()
        web = w
        if let p = lastPos { place(x: p.0, y: p.1, w: p.2, h: p.3, vis: p.4, top: p.5, vh: p.6) }
        if vid == id, w.url != nil { return } // 같은 영상이면 그대로 (다시 열기)
        id = vid
        pending = []
        ready = false
        var s = "https://m.youtube.com/watch?v=\(vid)"
        if t > 3 { s += "&t=\(t)s" }
        if let u = URL(string: s) { w.load(URLRequest(url: u)) }
    }

    private func close() {
        id = ""
        pending = []
        ready = false
        lastPos = nil
        clip.isHidden = true
        web?.stopLoading()
        web?.removeFromSuperview() // 소리가 남지 않게 화면을 버림 (다음에 새로)
        web = nil
    }

    private func place(x: Double, y: Double, w: Double, h: Double, vis: Bool, top: Double, vh: Double) {
        lastPos = (x, y, w, h, vis, top, vh)
        guard let web, let host else { return }
        // 위쪽 고정 막대 밑·화면 안에서만 보이게 잘라 냄 (스크롤하면 막대 밑으로 들어감)
        let y0 = max(y, top), y1 = min(y + h, vh > 0 ? vh : Double(host.bounds.height))
        let ch = y1 - y0
        clip.isHidden = !vis || ch < 20 || w < 20
        if clip.isHidden { return }
        clip.frame = CGRect(x: x, y: y0, width: w, height: ch)
        let f = CGRect(x: 0, y: y - y0, width: w, height: h)
        if web.frame != f { web.frame = f }
        if clip.superview !== host { host.addSubview(clip) }
        host.bringSubviewToFront(clip)
    }

    private func run(_ c: String, _ arg: String?) {
        let js = "window.__yw&&__yw.cmd('\(c)'\(arg.map { "," + $0 } ?? ""))"
        guard let web, ready else { pending.append(js); return }
        web.evaluateJavaScript(js, completionHandler: nil)
    }

    // 유튜브 화면 → 상태
    fileprivate func state(_ body: Any) {
        // 유튜브 화면 위 단추(⛶·⟳·✕) → 웹 화면
        if let d = body as? [String: Any], let c = d["cmd"] as? String, ["fs", "x", "rot"].contains(c) {
            host?.evaluateJavaScript("window.__ywCmd&&window.__ywCmd('\(c)')", completionHandler: nil)
            return
        }
        guard let d = body as? [String: Any], let data = try? JSONSerialization.data(withJSONObject: d), let s = String(data: data, encoding: .utf8) else { return }
        if (d["ok"] as? Bool) == true, !ready, let web {
            ready = true
            let p = pending; pending = []
            p.forEach { web.evaluateJavaScript($0, completionHandler: nil) }
        }
        host?.evaluateJavaScript("window.__ywState&&window.__ywState(\(s))", completionHandler: nil)
    }

    // 유튜브 안에서 다른 곳으로 가는 것: 유튜브·구글(로그인 등)은 이 화면에서, 그 밖은 사파리로
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = action.request.url, let h = u.host, action.targetFrame?.isMainFrame != false else { return decisionHandler(.allow) }
        let ok = h.hasSuffix("youtube.com") || h.hasSuffix("google.com") || h.hasSuffix("gstatic.com") || h.hasSuffix("googlevideo.com")
        if !ok && (u.scheme == "http" || u.scheme == "https") { UIApplication.shared.open(u); return decisionHandler(.cancel) }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { state(["err": error.localizedDescription]) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { state(["err": error.localizedDescription]) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = action.request.url { UIApplication.shared.open(u) }
        return nil
    }

    // m.youtube.com 영상 페이지: 영상만 화면에 꽉 차게, 재생 상태를 앱으로
    static let pageJS = #"""
    (function () {
      if (window.__yw) return;
      var css = 'html,body{background:#000!important;overflow:hidden!important}'
        + '#player-container-id,.player-container,ytm-player,#player{position:fixed!important;top:0!important;left:0!important;right:0!important;bottom:0!important;width:100vw!important;height:100vh!important;max-height:none!important;min-height:0!important;margin:0!important;padding:0!important;transform:none!important;z-index:2147483646!important;background:#000!important}'
        + '#movie_player,.html5-video-player,.html5-video-container{width:100%!important;height:100%!important}'
        + '#movie_player video,.html5-main-video{width:100%!important;height:100%!important;left:0!important;top:0!important;object-fit:contain!important}'
        + 'ytm-mobile-topbar-renderer,.mobile-topbar-header,ytm-pivot-bar-renderer,ytm-single-column-watch-next-results-renderer,.watch-below-the-player,ytm-engagement-panel-section-list-renderer,ytm-upsell-dialog-renderer,.upsell-dialog-lightbox,ytm-consent-bump-v2-renderer,.fullscreen-icon,.ytp-fullscreen-button,button[aria-label*="전체 화면"],button[aria-label*="ull screen"]{display:none!important}';
      function addCss() {
        if (document.getElementById('__ywcss')) return;
        var st = document.createElement('style'); st.id = '__ywcss'; st.textContent = css;
        (document.head || document.documentElement).appendChild(st);
      }
      addCss();
      document.addEventListener('DOMContentLoaded', addCss);
      var post = function (o) { try { webkit.messageHandlers.yw.postMessage(o); } catch (e) { } };
      var last = '', sized = 0;
      setInterval(function () {
        addCss();
        var v = document.querySelector('#movie_player video, video');
        if (v && sized < 6) { sized++; window.dispatchEvent(new Event('resize')); } // 플레이어가 새 크기에 맞추게
        var p = document.querySelector('.html5-video-player');
        if (p && p.classList.contains('ad-showing')) return; // 광고 중에는 알리지 않음
        var o = { ok: !!(v && v.readyState > 0), t: v ? Math.round(v.currentTime * 10) / 10 : 0, d: v && isFinite(v.duration) ? v.duration : 0, p: v ? v.paused : true, e: v ? v.ended : false, r: v ? v.playbackRate : 1 };
        var k = JSON.stringify(o);
        if (k !== last) { last = k; post(o); }
      }, 250);
      // 화면 위 조작 (12-25 사용자: TubeDeck 모드와 같은 모양으로, 화면을 눌러도 멈추지 않게)
      // 유튜브 화면의 조작은 모두 숨기고, 맨 위에 투명한 판을 깔아 터치는 모두 여기서 받음 (유튜브 페이지로 가지 않음)
      var I = {
        play: '<svg viewBox="0 0 24 24"><path d="M8 5v14l11-7z"/></svg>',
        pause: '<svg viewBox="0 0 24 24"><path d="M6 19h4V5H6v14zm8-14v14h4V5h-4z"/></svg>',
        back: '<svg viewBox="0 0 24 24"><path d="M11.99 5V1l-5 5 5 5V7c3.31 0 6 2.69 6 6s-2.69 6-6 6-6-2.69-6-6h-2c0 4.42 3.58 8 8 8s8-3.58 8-8-3.58-8-8-8z"/><text x="12" y="16" font-size="6.5" text-anchor="middle" fill="white" font-family="-apple-system">10</text></svg>',
        fwd: '<svg viewBox="0 0 24 24"><path d="M12.01 5V1l5 5-5 5V7c-3.31 0-6 2.69-6 6s2.69 6 6 6 6-2.69 6-6h2c0 4.42-3.58 8-8 8s-8-3.58-8-8 3.58-8 8-8z"/><text x="12" y="16" font-size="6.5" text-anchor="middle" fill="white" font-family="-apple-system">10</text></svg>',
        fs: '<svg viewBox="0 0 24 24"><path d="M7 14H5v5h5v-2H7v-3zm-2-4h2V7h3V5H5v5zm12 7h-3v2h5v-5h-2v3zM14 5v2h3v3h2V5h-5z"/></svg>',
        pip: '<svg viewBox="0 0 24 24"><path d="M19 7h-8v6h8V7zm2-4H3c-1.1 0-2 .9-2 2v14c0 1.1.9 1.98 2 1.98h18c1.1 0 2-.88 2-1.98V5c0-1.1-.9-2-2-2zm0 16.01H3V4.98h18v14.03z"/></svg>',
        x: '<svg viewBox="0 0 24 24"><path d="M19 6.41 17.59 5 12 10.59 6.41 5 5 6.41 10.59 12 5 17.59 6.41 19 12 13.41 17.59 19 19 17.59 13.41 12z"/></svg>',
        snd: '<svg viewBox="0 0 24 24"><path d="M3 9v6h4l5 5V4L7 9H3zm13.5 3c0-1.77-1.02-3.29-2.5-4.03v8.05c1.48-.73 2.5-2.25 2.5-4.02zM14 3.23v2.06c2.89.86 5 3.54 5 6.71s-2.11 5.85-5 6.71v2.06c4.01-.91 7-4.49 7-8.77s-2.99-7.86-7-8.77z"/></svg>',
        mute: '<svg viewBox="0 0 24 24"><path d="M16.5 12c0-1.77-1.02-3.29-2.5-4.03v2.21l2.45 2.45c.03-.2.05-.41.05-.63zm2.5 0c0 .94-.2 1.82-.54 2.64l1.51 1.51C20.63 14.91 21 13.5 21 12c0-4.28-2.99-7.86-7-8.77v2.06c2.89.86 5 3.54 5 6.71zM4.27 3 3 4.27 7.73 9H3v6h4l5 5v-6.73l4.25 4.25c-.67.52-1.42.93-2.25 1.18v2.06c1.38-.31 2.63-.95 3.69-1.81L19.73 21 21 19.73l-9-9L4.27 3zM12 4 9.91 6.09 12 8.18V4z"/></svg>',
        gear: '<svg viewBox="0 0 24 24"><path d="M19.14 12.94c.04-.3.06-.61.06-.94 0-.32-.02-.64-.07-.94l2.03-1.58a.49.49 0 0 0 .12-.61l-1.92-3.32a.488.488 0 0 0-.59-.22l-2.39.96c-.5-.38-1.03-.7-1.62-.94l-.36-2.54a.484.484 0 0 0-.48-.41h-3.84c-.24 0-.43.17-.47.41l-.36 2.54c-.59.24-1.13.57-1.62.94l-2.39-.96c-.22-.08-.47 0-.59.22L2.74 8.87c-.12.21-.08.47.12.61l2.03 1.58c-.05.3-.09.63-.09.94s.02.64.07.94l-2.03 1.58a.49.49 0 0 0-.12.61l1.92 3.32c.12.22.37.29.59.22l2.39-.96c.5.38 1.03.7 1.62.94l.36 2.54c.05.24.24.41.48.41h3.84c.24 0 .44-.17.47-.41l.36-2.54c.59-.24 1.13-.56 1.62-.94l2.39.96c.22.08.47 0 .59-.22l1.92-3.32c.12-.22.07-.47-.12-.61l-2.01-1.58zM12 15.6c-1.98 0-3.6-1.62-3.6-3.6s1.62-3.6 3.6-3.6 3.6 1.62 3.6 3.6-1.62 3.6-3.6 3.6z"/></svg>',
        rot: '<svg viewBox="0 0 24 24"><path d="M16.48 2.52c3.27 1.55 5.61 4.72 5.97 8.48h1.5C23.44 4.84 18.29 0 12 0l-.66.03 3.81 3.81 1.33-1.32zM7.52 21.48C4.25 19.94 1.91 16.76 1.55 13H.05C.56 19.16 5.71 24 12 24l.66-.03-3.81-3.81-1.33 1.32zM10.23 1.75 1.75 10.23c-.59.59-.59 1.54 0 2.12l9.9 9.9c.59.59 1.54.59 2.12 0l8.48-8.48c.59-.59.59-1.54 0-2.12l-9.9-9.9c-.59-.58-1.53-.58-2.12 0z"/></svg>'
      };
      var ucss = '.player-controls-container,.player-controls-content,.player-controls-background,.player-controls-top,.player-controls-middle,.player-controls-bottom,ytm-custom-control,.ytm-autonav-bar,.ytp-chrome-bottom,.ytp-chrome-top,.ytp-gradient-bottom,.ytp-gradient-top,.ytp-large-play-button,.ytp-pause-overlay,.ytp-ce-element,.ytp-endscreen-content,.ytp-cued-thumbnail-overlay,.player-controls-middle-core-buttons,.ytmClippableProgressBar,.ytProgressBarLineHost{display:none!important}'
        + '#__ywui{cursor:pointer;position:fixed;inset:0;z-index:2147483647;font:13px -apple-system,sans-serif;color:#fff;-webkit-user-select:none;user-select:none;-webkit-tap-highlight-color:transparent}'
        + '#__ywui .k{position:absolute;inset:0;opacity:0;transition:opacity .2s;pointer-events:none;background:linear-gradient(rgba(0,0,0,.4),rgba(0,0,0,0) 28%,rgba(0,0,0,0) 62%,rgba(0,0,0,.6))}'
        + '#__ywui.on .k{opacity:1;pointer-events:auto}'
        + '#__ywui button{border:0;background:transparent;padding:0;display:flex;align-items:center;justify-content:center;color:#fff}'
        + '#__ywui svg{fill:#fff;width:24px;height:24px;filter:drop-shadow(0 1px 2px rgba(0,0,0,.6))}'
        + '#__ywui .mid{position:absolute;left:0;right:0;top:50%;transform:translateY(-50%);display:flex;justify-content:center;align-items:center;gap:44px}'
        + '#__ywui .mid button{width:52px;height:52px;border-radius:50%;background:rgba(0,0,0,.35)}#__ywui .mid svg{width:30px;height:30px}'
        + '#__ywui .mid .pp{width:68px;height:68px}#__ywui .mid .pp svg{width:42px;height:42px}'
        + '#__ywui .bot{position:absolute;left:0;right:0;bottom:0;padding:0 8px 8px 4px;display:flex;align-items:center;gap:6px}'
        + '#__ywui .tm{white-space:nowrap;font-variant-numeric:tabular-nums;font-size:12px;text-shadow:0 1px 2px #000;min-width:86px}'
        + '#__ywui .sp{flex:1}#__ywui .bot button{width:40px;height:40px}'
        + '#__ywui .rail{position:absolute;left:14px;right:14px;bottom:50px;height:24px;display:flex;align-items:center}'
        + '#__ywui .rail i{position:relative;display:block;width:100%;height:3px;border-radius:2px;background:rgba(255,255,255,.3)}'
        + '#__ywui .rail b{position:absolute;left:0;top:0;bottom:0;background:#ff3d3d;border-radius:2px}'
        + '#__ywui .rail u{position:absolute;top:50%;width:13px;height:13px;margin:-6.5px 0 0 -6.5px;border-radius:50%;background:#ff3d3d}'
        + '#__ywui .top{position:absolute;top:max(8px,env(safe-area-inset-top));right:8px;display:flex;gap:6px}#__ywui .top button{width:40px;height:40px;border-radius:50%;background:rgba(0,0,0,.35)}'
        + '#__ywui:not(.full) .top{display:none}#__ywui.full .fs{display:none}'
        + '#__ywui .menu{position:absolute;right:8px;bottom:52px;min-width:190px;max-height:calc(100% - 64px);overflow:auto;background:rgba(28,28,30,.96);border-radius:12px;padding:6px 0;display:none;pointer-events:auto;font-size:14px}'
        + '#__ywui .menu.on{display:block}#__ywui .menu div{padding:10px 16px;display:flex;justify-content:space-between;gap:16px}#__ywui .menu div.h{opacity:.6;font-size:12px;padding:8px 16px 4px}#__ywui .menu div.sel{color:#ff6b6b;font-weight:600}';
      var ui = null, hideT = 0, drag = null, userMuted = false;
      function fmt(t) { t = Math.max(0, Math.floor(t || 0)); var h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, s = t % 60; return (h ? h + ':' + (m < 10 ? '0' : '') : '') + m + ':' + (s < 10 ? '0' : '') + s; }
      function vid() { return document.querySelector('#movie_player video, video'); }
      function show(keep) { if (!ui) return; ui.classList.add('on'); clearTimeout(hideT); if (!keep) hideT = setTimeout(function () { var v = vid(), m = ui.querySelector('.menu.on'); if (!drag && !m && v && !v.paused) ui.classList.remove('on'); }, 3000); }
      function q(sel) { return ui.querySelector(sel); }
      function mkUi() {
        if (ui) { if (!ui.isConnected) document.documentElement.appendChild(ui); return; }
        var st = document.createElement('style'); st.textContent = ucss; document.documentElement.appendChild(st);
        ui = document.createElement('div'); ui.id = '__ywui';
        ui.innerHTML = '<div class="k"><div class="top"><button class="pip">' + I.pip + '</button><button class="rot">' + I.rot + '</button><button class="x">' + I.x + '</button></div>'
          + '<div class="mid"><button class="b10">' + I.back + '</button><button class="pp">' + I.play + '</button><button class="f10">' + I.fwd + '</button></div>'
          + '<div class="rail"><i><b></b><u></u></i></div>'
          + '<div class="bot"><button class="snd">' + I.snd + '</button><span class="tm">0:00 / 0:00</span><span class="sp"></span><button class="gear">' + I.gear + '</button></div></div>';
        document.documentElement.appendChild(ui);
        var tap = function (sel, fn) { q(sel).addEventListener('click', function (e) { e.stopPropagation(); fn(); show(); }); };
        tap('.pp', function () { var v = vid(); if (v) { if (v.paused) { var p = v.play(); if (p && p.catch) p.catch(function () { }); } else v.pause(); } });
        tap('.b10', function () { var v = vid(); if (v) v.currentTime = Math.max(0, v.currentTime - 10); });
        tap('.f10', function () { var v = vid(); if (v && v.duration) v.currentTime = Math.min(v.duration - 0.5, v.currentTime + 10); });
        tap('.x', function () { post({ cmd: 'x' }); });
        tap('.rot', function () { post({ cmd: 'rot' }); });
        tap('.pip', function () { if (window.__tdPip) window.__tdPip(); });
        tap('.snd', function () { var v = vid(); if (v) { v.muted = !v.muted; userMuted = v.muted; } });
        // ⚙ 재생 속도·화질·자막 (유튜브 플레이어의 메뉴가 숨겨져 있어서)
        var menu = document.createElement('div'); menu.className = 'menu'; q('.k').appendChild(menu);
        var mp = function () { return document.getElementById('movie_player'); };
        var QN = { highres: '4K+', hd2160: '2160p', hd1440: '1440p', hd1080: '1080p', hd720: '720p', large: '480p', medium: '360p', small: '240p', tiny: '144p', auto: '자동' };
        function openMenu(page) {
          var v = vid(), p = mp(), h = '';
          if (page === 'speed') {
            h += '<div class="h">재생 속도</div>';
            [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2].forEach(function (r) { h += '<div data-r="' + r + '" class="' + (v && v.playbackRate === r ? 'sel' : '') + '">' + (r === 1 ? '보통' : r + 'x') + '</div>'; });
          } else if (page === 'q') {
            var L = []; try { L = p.getAvailableQualityLevels() || []; } catch (e) { }
            var cur = ''; try { cur = p.getPlaybackQuality(); } catch (e) { }
            h += '<div class="h">화질</div>';
            if (!L.length) h += '<div>이 영상은 화질을 고를 수 없어요</div>';
            L.forEach(function (x) { h += '<div data-q="' + x + '" class="' + (x === cur ? 'sel' : '') + '">' + (QN[x] || x) + '</div>'; });
          } else {
            var cur2 = ''; try { cur2 = p.getPlaybackQuality(); } catch (e) { }
            h += '<div data-p="speed">재생 속도<span>' + (v && v.playbackRate !== 1 ? v.playbackRate + 'x' : '보통') + '</span></div>';
            h += '<div data-p="q">화질<span>' + (QN[cur2] || cur2 || '자동') + '</span></div>';
            h += '<div data-c="1">자막<span>켜기/끄기</span></div>';
          }
          menu.innerHTML = h; menu.classList.add('on'); show(true);
        }
        tap('.gear', function () { if (menu.classList.contains('on')) menu.classList.remove('on'); else openMenu(''); });
        menu.addEventListener('click', function (e) {
          e.stopPropagation(); var d = e.target.closest('div'); if (!d) return;
          var v = vid(), p = mp();
          if (d.dataset.p) return openMenu(d.dataset.p);
          if (d.dataset.r && v) v.playbackRate = +d.dataset.r;
          if (d.dataset.q && p) { try { p.setPlaybackQualityRange(d.dataset.q, d.dataset.q); } catch (x) { } try { p.setPlaybackQuality(d.dataset.q); } catch (x) { } }
          if (d.dataset.c && p) { try { if (p.toggleSubtitles) p.toggleSubtitles(); else { p.loadModule('captions'); } } catch (x) { } }
          if (d.dataset.r || d.dataset.q || d.dataset.c) { menu.classList.remove('on'); show(); }
        });
        // 진행 막대: 끌어서 옮김
        var rail = q('.rail'), at = function (e) { var r = rail.getBoundingClientRect(), x = (e.touches ? e.touches[0] : e).clientX; return Math.max(0, Math.min(1, (x - r.left) / r.width)); };
        rail.addEventListener('touchstart', function (e) { e.stopPropagation(); drag = at(e); paint(); show(true); }, { passive: true });
        rail.addEventListener('touchmove', function (e) { e.stopPropagation(); drag = at(e); paint(); }, { passive: true });
        rail.addEventListener('touchend', function (e) { e.stopPropagation(); var v = vid(); if (v && v.duration && drag != null) v.currentTime = v.duration * drag; drag = null; show(); });
        rail.addEventListener('click', function (e) { e.stopPropagation(); });
        // 빈 곳을 누르면 조작을 보이고·숨김 (영상은 멈추지 않음)
        ui.addEventListener('click', function (e) { if (e.target.closest('button, .rail, .menu')) return; var mo = ui.querySelector('.menu.on'); if (mo) { mo.classList.remove('on'); show(); return; } if (ui.classList.contains('on')) { var v = vid(); if (v && !v.paused) ui.classList.remove('on'); } else show(); });
        show();
      }
      function paint() {
        var v = vid(); if (!ui || !v) return;
        var d = v.duration || 0, f = drag != null ? drag : (d ? v.currentTime / d : 0);
        q('.rail b').style.width = (f * 100) + '%'; q('.rail u').style.left = (f * 100) + '%';
        q('.tm').textContent = fmt(d * f) + ' / ' + fmt(d);
        q('.pp').innerHTML = v.paused ? I.play : I.pause;
        q('.snd').innerHTML = v.muted ? I.mute : I.snd;
      }
      setInterval(function () {
        mkUi(); var v = vid(); if (!v) return;
        // 유튜브 모바일 화면은 소리 없이 자동 재생 → 사용자가 끈 게 아니면 소리를 켬
        var pl0 = document.querySelector('.html5-video-player');
        if (!userMuted && v.muted && !v.paused && !(pl0 && pl0.classList.contains('ad-showing'))) v.muted = false;
        paint();
        if (v.paused && !ui.classList.contains('on')) show(true);
      }, 250);
      window.__yw = {
        cmd: function (c, a) {
          if (c === 'full') { mkUi(); if (ui) ui.classList.toggle('full', !!a); return; }
          if (c === 'pip') { if (window.__tdPip) window.__tdPip(); return; }
          var v = document.querySelector('#movie_player video, video'); if (!v) return;
          if (c === 'play') { var pr = v.play(); if (pr && pr.catch) pr.catch(function () { }); }
          else if (c === 'pause') v.pause();
          else if (c === 'seek') v.currentTime = a;
          else if (c === 'rate') v.playbackRate = a;
          else if (c === 'vol') { v.volume = a[0]; v.muted = !!a[1]; }
        }
      };
    })();
    """#
}

/// WKUserContentController 가 붙잡아 생기는 순환 참조를 피함
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var o: YwOverlay?
    init(_ o: YwOverlay) { self.o = o }
    func userContentController(_ ucc: WKUserContentController, didReceive msg: WKScriptMessage) { o?.state(msg.body) }
}
