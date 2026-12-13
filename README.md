# Mine-Media for iOS (© octopusy)

아이폰·아이패드용 TubeDeck (이후 MineMusic). PC·안드로이드판과 같은 Go 엔진을 앱 안에 라이브러리로 넣고, 엔진 화면(127.0.0.1)을 WKWebView 로 보여 줍니다.

## 받기·설치
1. 이 저장소의 **Actions** → **TubeDeck iOS** → 맨 위(초록 ✓) 실행 → 아래 **Artifacts** 의 `TubeDeck-ipa` 받기 (zip 안에 .ipa)
2. 아이폰의 **SideStore** 로 .ipa 설치 (무료 Apple ID: 7일마다 SideStore 가 다시 서명, SideStore 포함 앱 3개까지)

## 구성
- `tubedeck/` : 엔진 소스 (Mine-Media 의 tubedeck 폴더를 그대로 복사. 원본은 PC의 소스 묶음)
  - `ios.go` : 앱이 부르는 `TubeDeckStart(데이터 폴더)` · `TubeDeckPort()`
- `ios-tubedeck/` : 앱 (Swift). `project.yml` 로 XcodeGen 이 Xcode 프로젝트를 만듦
- `.github/workflows/tubedeck-ios.yml` : 맥 빌드 서버에서 엔진 → 앱 → 서명 없는 .ipa

## 아이폰에서 영상 재생
- 아이폰은 iOS 17.1 이상 필요 (ManagedMediaSource). 아이패드는 iPadOS 16 이상.
