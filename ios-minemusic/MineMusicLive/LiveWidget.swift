import WidgetKit
import SwiftUI
import ActivityKit

// MineMusic 잠금 화면 카드 (실시간 현황): 목록·순서, 곡 음량 모양, 이전·다음 곡, 설정 상태
@main
struct MMLiveBundle: WidgetBundle {
    var body: some Widget { MMLiveWidget() }
}

struct MMLiveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MMActivityAttributes.self) { ctx in
            LockCard(s: ctx.state)
                .activityBackgroundTint(Color.black.opacity(0.18))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text("\(ctx.state.pos) / \(ctx.state.total)").font(.caption).foregroundColor(.white.opacity(0.8)) }
                DynamicIslandExpandedRegion(.center) { Text(ctx.state.cur).font(.caption).lineLimit(1) }
                DynamicIslandExpandedRegion(.bottom) { if !ctx.state.nextT.isEmpty { Text("다음 곡 · \(ctx.state.nextT)").font(.caption2).lineLimit(1).foregroundColor(.white.opacity(0.7)) } }
            } compactLeading: {
                Image(systemName: "music.note")
            } compactTrailing: {
                Text("\(ctx.state.pos)").font(.caption2)
            } minimal: {
                Image(systemName: "music.note")
            }
        }
    }
}

struct LockCard: View {
    let s: MMActivityAttributes.ContentState
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: s.playing ? "waveform" : "pause.fill").font(.system(size: 11, weight: .semibold)).foregroundColor(Color(hex: s.c1))
                Text(s.list).font(.system(size: 12)).foregroundColor(.white.opacity(0.85)).lineLimit(1)
                Spacer(minLength: 4)
                Text("\(s.pos) / \(s.total)").font(.system(size: 12, weight: .semibold)).foregroundColor(.white)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(Color.white.opacity(0.18)))
            }
            Wave(levels: s.wave, c1: Color(hex: s.c1), c2: Color(hex: s.c2)).frame(height: 34)
            Rectangle().fill(Color.white.opacity(0.16)).frame(height: 0.5)
            HStack(alignment: .top, spacing: 10) {
                SongCell(label: "이전 곡", t: s.prevT, a: s.prevA, img: s.prevImg)
                SongCell(label: "다음 곡", t: s.nextT, a: s.nextA, img: s.nextImg)
            }
            if !s.tags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(s.tags, id: \.self) { t in
                        Text(t).font(.system(size: 10.5)).foregroundColor(.white.opacity(0.85))
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.22)))
                            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.5))
                    }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
    }
}

struct SongCell: View {
    let label: String, t: String, a: String, img: Data?
    var body: some View {
        HStack(spacing: 8) {
            Group {
                if let img, let ui = UIImage(data: img) { Image(uiImage: ui).resizable().scaledToFill() }
                else { ZStack { Color.white.opacity(0.12); Image(systemName: "music.note").font(.system(size: 12)).foregroundColor(.white.opacity(0.6)) } }
            }
            .frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.system(size: 9.5)).foregroundColor(.white.opacity(0.6))
                Text(t.isEmpty ? "—" : t).font(.system(size: 12, weight: .semibold)).foregroundColor(.white).lineLimit(1)
                if !a.isEmpty { Text(a).font(.system(size: 10.5)).foregroundColor(.white.opacity(0.7)).lineLimit(1) }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Wave: View {
    let levels: [UInt8], c1: Color, c2: Color
    var body: some View {
        GeometryReader { g in
            let n = max(1, levels.count), gap: CGFloat = 2.5, w = max(1, (g.size.width - gap * CGFloat(n - 1)) / CGFloat(n))
            HStack(alignment: .center, spacing: gap) {
                ForEach(0..<n, id: \.self) { i in
                    let v = levels.isEmpty ? 0.15 : CGFloat(levels[i]) / 100
                    RoundedRectangle(cornerRadius: w / 2)
                        .fill(LinearGradient(colors: [c1, c2], startPoint: .bottom, endPoint: .top))
                        .frame(width: w, height: max(3, v * g.size.height))
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
    }
}

extension Color {
    init(hex: String) {
        var h = hex.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: h).scanHexInt64(&v)
        if h.count != 6 { v = 0x9BE7FF }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
