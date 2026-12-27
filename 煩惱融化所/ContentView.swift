import SwiftUI

/// 「煩惱融化所」主畫面，引導使用者經歷三個療癒步驟：
/// 1. 寫下煩惱並封存進雪球
/// 2. 靜靜看著雪球在倒數中融化
/// 3. 接收一句溫暖的療癒話語
struct ContentView: View {
    /// 監聽 App 前景／背景生命週期狀態，用於自動控制背景音樂播放與暫停。
    @Environment(\.scenePhase) private var scenePhase

    /// 目前所在步驟：`1` 輸入煩惱、`2` 雪球融化倒數、`3` 顯示暖心結語。
    @State private var step = 1
    /// 使用者輸入的煩惱文字內容。
    @State private var worry = ""
    /// 雪球開始融化的時間點，用以精準計算經過時間與進度。
    @State private var meltStartDate: Date?
    /// 融化完成後隨機抽選顯示的療癒語錄。
    @State private var quote = ""
    /// 背景音樂播放器實例。
    @State private var musicPlayer = BackgroundMusicPlayer()

    /// 整個雪球融化過程的總時長（秒）。
    private let meltDuration: TimeInterval = 60.0

    /// 融化完成後隨機顯示的療癒金句清單。
    let quotes = [
        "煩惱已經隨著雪球融化了，深呼吸，一切都會好起來的。",
        "你已經做得很好了，接下來就放心交給時間吧。",
        "烏雲終究會散去，溫暖的陽光一直都在等著你。",
        "把心清空一點，才裝得下接下來的好運氣喔。"
    ]

    var body: some View {
        ZStack {
            // 底層：緩慢流動的夜色網格漸層背景。
            AmbientGradientBackground()
                .ignoresSafeArea()

            // 中層：細緻飄雪動畫效果。
            SnowfallView()
                .ignoresSafeArea()

            // 前景：主要互動介面。
            VStack(spacing: 24) {
                Text("煩惱融化所")
                    .font(.largeTitle)
                    .bold()
                    .foregroundStyle(.white)
                    .padding(.top, 40)

                Spacer()

                if step == 1 {
                    // 步驟一：顯示完整未融化的雪球與煩惱輸入欄位。
                    RealisticSnowballView(meltProgress: 0, isMelting: false)

                    TextField("寫下讓你煩心的事...", text: $worry)
                        .padding()
                        .background(Color.white)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        // 強制套用淺色模式，確保白底黑字在深色模式下依然清晰可讀。
                        .environment(\.colorScheme, .light)
                        .padding(.horizontal, 30)

                    Spacer()

                    Button("封存進雪球") {
                        meltStartDate = .now
                        withAnimation(.easeInOut(duration: 0.45)) {
                            step = 2
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
                    .disabled(worry.isEmpty)
                    .padding(.bottom, 40)
                } else if step == 2 {
                    // 步驟二：透過時間軸持續更新融化進度與剩餘秒數。
                    TimelineView(.animation) { timeline in
                        let start = meltStartDate ?? timeline.date
                        let elapsed = max(0.0, timeline.date.timeIntervalSince(start))
                        let progress = min(elapsed / meltDuration, 1.0)
                        let remainingSeconds = max(0, Int(ceil(meltDuration - elapsed)))

                        VStack(spacing: 18) {
                            RealisticSnowballView(
                                meltProgress: progress,
                                isMelting: true,
                                worryText: worry
                            )

                            Text("雪球融化中... 剩餘 \(remainingSeconds) 秒")
                                .foregroundStyle(.white.opacity(0.92))
                                // 使用等寬數字避免倒數跳動時造成文字寬度抖動。
                                .monospacedDigit()
                        }
                    }

                    Spacer()
                } else if step == 3 {
                    // 步驟三：顯示星光圖示、隨機療癒金句與重新開始按鈕。
                    Image(systemName: "sparkles")
                        .font(.system(size: 70))
                        .foregroundStyle(.yellow)

                    Text(quote)
                        .font(.title3)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)

                    Spacer()

                    Button("再放下一件煩惱") {
                        worry = ""
                        meltStartDate = nil
                        withAnimation(.easeInOut(duration: 0.4)) {
                            step = 1
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .padding(.bottom, 40)
                }
            }
        }
        // 右上角懸浮的背景音樂靜音／開啟切換按鈕。
        .overlay(alignment: .topTrailing) {
            Button {
                musicPlayer.toggleMute()
            } label: {
                Image(systemName: musicPlayer.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.12), in: Circle())
            }
            .accessibilityLabel(musicPlayer.isMuted ? "開啟背景音樂" : "關閉背景音樂")
            .padding(.top, 16)
            .padding(.trailing, 20)
        }
        .onAppear {
            // 畫面首次出現時嘗試啟動背景音樂。
            musicPlayer.startIfNeeded()
        }
        .onChange(of: scenePhase) { _, newPhase in
            // 依據 App 進入背景或返回前景的狀態同步暫停或恢復音樂。
            musicPlayer.handleScenePhaseChange(newPhase)
        }
        .task(id: step) {
            // 當進入步驟二時啟動非同步計時迴圈，待倒數結束後切換至步驟三。
            guard step == 2 else { return }
            let start = meltStartDate ?? .now
            meltStartDate = start

            while !Task.isCancelled && step == 2 {
                let remaining = max(0.0, meltDuration - Date.now.timeIntervalSince(start))
                if remaining <= 0 {
                    quote = quotes.randomElement() ?? quotes[0]
                    withAnimation(.easeInOut(duration: 0.6)) {
                        step = 3
                    }
                    return
                }
                // 每次最多休眠 0.25 秒，確保倒數結束時能即時切換畫面。
                try? await Task.sleep(for: .seconds(min(remaining, 0.25)))
            }
        }
    }
}

/// 緩慢流動的療癒夜色網格漸層背景（3×3 `MeshGradient`），在多組夜色盤間柔和循環過渡。
private struct AmbientGradientBackground: View {
    /// 偵測系統是否開啟「減少動態效果」設定，開啟時會暫停背景流動動畫。
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 四組精選夜色配色盤（各為 3×3 網格共 9 個頂點色），循環過渡同時維持白色文字的高對比可讀性。
    private let palettes: [[Color]] = [
        // 靜謐靛夜
        [
            Color(red: 0.17, green: 0.14, blue: 0.42),
            Color(red: 0.24, green: 0.19, blue: 0.54),
            Color(red: 0.14, green: 0.20, blue: 0.45),
            Color(red: 0.12, green: 0.13, blue: 0.34),
            Color(red: 0.22, green: 0.17, blue: 0.46),
            Color(red: 0.11, green: 0.18, blue: 0.36),
            Color(red: 0.05, green: 0.05, blue: 0.14),
            Color(red: 0.07, green: 0.06, blue: 0.18),
            Color(red: 0.04, green: 0.06, blue: 0.13)
        ],
        // 微光紫霧
        [
            Color(red: 0.25, green: 0.15, blue: 0.44),
            Color(red: 0.34, green: 0.20, blue: 0.52),
            Color(red: 0.26, green: 0.16, blue: 0.42),
            Color(red: 0.19, green: 0.12, blue: 0.35),
            Color(red: 0.31, green: 0.19, blue: 0.46),
            Color(red: 0.18, green: 0.13, blue: 0.33),
            Color(red: 0.07, green: 0.05, blue: 0.15),
            Color(red: 0.10, green: 0.06, blue: 0.19),
            Color(red: 0.06, green: 0.04, blue: 0.13)
        ],
        // 深海極光
        [
            Color(red: 0.10, green: 0.24, blue: 0.39),
            Color(red: 0.12, green: 0.31, blue: 0.44),
            Color(red: 0.15, green: 0.22, blue: 0.44),
            Color(red: 0.09, green: 0.21, blue: 0.34),
            Color(red: 0.14, green: 0.29, blue: 0.42),
            Color(red: 0.10, green: 0.19, blue: 0.35),
            Color(red: 0.04, green: 0.08, blue: 0.15),
            Color(red: 0.05, green: 0.10, blue: 0.18),
            Color(red: 0.04, green: 0.07, blue: 0.14)
        ],
        // 暮色暖紫
        [
            Color(red: 0.26, green: 0.16, blue: 0.38),
            Color(red: 0.36, green: 0.21, blue: 0.41),
            Color(red: 0.28, green: 0.19, blue: 0.44),
            Color(red: 0.20, green: 0.13, blue: 0.30),
            Color(red: 0.34, green: 0.21, blue: 0.38),
            Color(red: 0.20, green: 0.15, blue: 0.34),
            Color(red: 0.08, green: 0.05, blue: 0.13),
            Color(red: 0.11, green: 0.07, blue: 0.16),
            Color(red: 0.06, green: 0.05, blue: 0.13)
        ]
    ]

    /// 完整循環四組配色盤一次所需的秒數。
    private let cycleDuration: TimeInterval = 28.0

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let elapsed = timeline.date.timeIntervalSinceReferenceDate
            MeshGradient(
                width: 3,
                height: 3,
                points: meshPoints(at: elapsed),
                colors: blendedColors(at: elapsed),
                smoothsColors: true,
                colorSpace: .perceptual
            )
        }
    }

    /// 根據經過時間計算 3×3 網格控制點座標，固定四個角落並讓內部與邊緣中點以不同頻率緩慢擺動。
    private func meshPoints(at time: TimeInterval) -> [SIMD2<Float>] {
        let topMidX = Float(0.5 + 0.12 * sin(time * 0.21))
        let midLeftY = Float(0.5 + 0.10 * cos(time * 0.19))
        let centerX = Float(0.5 + 0.14 * cos(time * 0.17))
        let centerY = Float(0.5 + 0.12 * sin(time * 0.23))
        let midRightY = Float(0.5 + 0.10 * sin(time * 0.16))
        let bottomMidX = Float(0.5 + 0.12 * cos(time * 0.20))

        return [
            SIMD2(0.0, 0.0), SIMD2(topMidX, 0.0), SIMD2(1.0, 0.0),
            SIMD2(0.0, midLeftY), SIMD2(centerX, centerY), SIMD2(1.0, midRightY),
            SIMD2(0.0, 1.0), SIMD2(bottomMidX, 1.0), SIMD2(1.0, 1.0)
        ]
    }

    /// 根據經過時間在相鄰兩組配色盤之間使用餘弦緩動進行感知色彩混合，產生無縫色調變化。
    private func blendedColors(at time: TimeInterval) -> [Color] {
        let remainder = time.truncatingRemainder(dividingBy: cycleDuration)
        let normalized = (remainder >= 0 ? remainder : remainder + cycleDuration) / cycleDuration
        let scaled = normalized * Double(palettes.count)
        let currentIndex = Int(scaled) % palettes.count
        let nextIndex = (currentIndex + 1) % palettes.count
        let rawFraction = scaled - floor(scaled)
        let smoothFraction = 0.5 - 0.5 * cos(rawFraction * .pi)

        return zip(palettes[currentIndex], palettes[nextIndex]).map { fromColor, toColor in
            fromColor.mix(with: toColor, by: smoothFraction, in: .perceptual)
        }
    }
}

#Preview {
    ContentView()
}
