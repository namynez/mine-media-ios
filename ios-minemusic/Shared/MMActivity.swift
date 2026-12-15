import Foundation
#if canImport(ActivityKit)
import ActivityKit

// 잠금 화면 카드(실시간 현황)에 넘기는 내용. 앱과 카드(부속 앱)가 함께 씀. 전체 4KB 안쪽이어야 함
@available(iOS 16.1, *)
struct MMActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var list: String          // 지금 듣는 목록
        var pos: Int              // 몇 번째 곡
        var total: Int
        var cur: String           // 지금 곡 제목 (다이내믹 아일랜드용)
        var prevT: String
        var prevA: String
        var prevImg: Data?        // 작은 앨범 그림 (JPEG, 36px)
        var nextT: String
        var nextA: String
        var nextImg: Data?
        var wave: [UInt8]         // 곡 전체 음량 모양 (0~100, 40칸)
        var c1: String            // 그래프 색 (#rrggbb)
        var c2: String
        var tags: [String]        // 평준화·EQ·취침
        var playing: Bool
    }
}
#endif
