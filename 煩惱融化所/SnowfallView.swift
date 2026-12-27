import SwiftUI

/// 繪製稀疏且細緻的飄雪覆蓋層，讓極細小的雪花粒子以不同景深輕柔飄過畫面。
struct SnowfallView: View {
    /// 偵測系統是否開啟「減少動態效果」輔助使用設定。
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 預先使用固定種子產生的雪花資料，確保每次重繪時粒子屬性保持穩定一致。
    private static let flakes: [SnowFlake] = {
        var rng = SeededGenerator(seed: 0x5EED_5A0F_1A4E)
        // 控制雪花數量偏少，讓整體飄雪氛圍維持寧靜、不雜亂。
        let count = 38
        return (0..<count).map { _ in
            // 透過指數分佈將景深稍微偏向較小、較遠的細微雪粒。
            let rawDepth = rng.nextUnit()
            let depth = pow(rawDepth, 1.35)

            return SnowFlake(
                normalizedX: rng.nextUnit(),
                normalizedY: rng.nextUnit(),
                depth: depth,
                radius: 0.75 + 1.35 * depth,
                fallSpeed: 14.0 + 24.0 * depth,
                windDrift: 3.0 + 5.5 * depth,
                swayAmplitude: 5.0 + 10.0 * rng.nextUnit(),
                swayFrequency: 0.32 + 0.48 * rng.nextUnit(),
                swayPhase: rng.nextUnit() * .pi * 2.0,
                baseOpacity: 0.18 + 0.46 * depth,
                twinkleSpeed: 0.8 + 1.4 * rng.nextUnit(),
                twinklePhase: rng.nextUnit() * .pi * 2.0
            )
        }
    }()

    var body: some View {
        // 若使用者開啟「減少動態效果」，則暫停時間軸動畫並維持靜止畫面。
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let elapsed = reduceMotion ? 0.0 : timeline.date.timeIntervalSinceReferenceDate

            Canvas { context, size in
                guard size.width > 0, size.height > 0 else { return }

                // 加上上下左右邊緣緩衝距離，讓雪花平順地進出螢幕邊界。
                let verticalSpan = size.height + 24.0
                let horizontalSpan = size.width + 24.0

                for flake in Self.flakes {
                    // 計算垂直飄落座標，超出底部後循環回到頂端。
                    let rawY = flake.normalizedY * verticalSpan + elapsed * flake.fallSpeed
                    let wrappedY = positiveModulo(rawY, verticalSpan) - 12.0

                    // 結合微風水平漂移與正弦波左右擺盪，並循環包覆水平座標。
                    let sway = sin(elapsed * flake.swayFrequency + flake.swayPhase) * flake.swayAmplitude
                    let rawX = flake.normalizedX * horizontalSpan + elapsed * flake.windDrift + sway
                    let wrappedX = positiveModulo(rawX, horizontalSpan) - 12.0

                    // 在畫面頂部與底部邊緣進行柔順淡入淡出，避免雪花突兀出現或消失。
                    let topFade = min(1.0, max(0.0, (wrappedY + 10.0) / 36.0))
                    let bottomFade = min(1.0, max(0.0, (size.height + 10.0 - wrappedY) / 48.0))
                    // 加入微幅閃爍效果，模擬雪花在夜光下輕微反光。
                    let twinkle = 0.84 + 0.16 * sin(elapsed * flake.twinkleSpeed + flake.twinklePhase)
                    let opacity = flake.baseOpacity * topFade * bottomFade * twinkle

                    guard opacity > 0.01 else { continue }

                    let center = CGPoint(x: wrappedX, y: wrappedY)
                    let r = flake.radius

                    if r >= 1.35 {
                        // 距離較近的細雪以放射狀漸層繪製，呈現柔和蓬鬆的粉雪邊緣。
                        let glowRadius = r * 1.65
                        let rect = CGRect(
                            x: center.x - glowRadius,
                            y: center.y - glowRadius,
                            width: glowRadius * 2.0,
                            height: glowRadius * 2.0
                        )
                        let gradient = Gradient(stops: [
                            .init(color: Color(red: 0.96, green: 0.98, blue: 1.0).opacity(opacity), location: 0.0),
                            .init(color: Color(red: 0.88, green: 0.94, blue: 1.0).opacity(opacity * 0.55), location: 0.55),
                            .init(color: Color(red: 0.84, green: 0.92, blue: 1.0).opacity(0.0), location: 1.0)
                        ])
                        context.fill(
                            Path(ellipseIn: rect),
                            with: .radialGradient(
                                gradient,
                                center: center,
                                startRadius: 0,
                                endRadius: glowRadius
                            )
                        )
                    } else {
                        // 距離較遠的微細雪塵直接繪製為清晰半透明的小光點。
                        let rect = CGRect(
                            x: center.x - r,
                            y: center.y - r,
                            width: r * 2.0,
                            height: r * 2.0
                        )
                        context.fill(
                            Path(ellipseIn: rect),
                            with: .color(Color(red: 0.94, green: 0.97, blue: 1.0).opacity(opacity))
                        )
                    }
                }
            }
        }
        // 停用觸控攔截，確保下層介面元件可正常互動。
        .allowsHitTesting(false)
    }

    /// 計算保證回傳非負數的浮點數取餘運算（範圍為 `0..<divisor`），用於座標無縫循環。
    private func positiveModulo(_ value: Double, _ divisor: Double) -> Double {
        let remainder = value.truncatingRemainder(dividingBy: divisor)
        return remainder >= 0 ? remainder : remainder + divisor
    }
}

/// 單一雪花粒子的屬性資料模型。
private struct SnowFlake: Sendable {
    /// 初始水平位置比例（`0...1`）。
    let normalizedX: Double
    /// 初始垂直位置比例（`0...1`）。
    let normalizedY: Double
    /// 景深比例（`0...1`），數值越大表示距離鏡頭越近。
    let depth: Double
    /// 雪花半徑（點）。
    let radius: Double
    /// 垂直下落速度（點/秒）。
    let fallSpeed: Double
    /// 受微風影響的水平漂移速度（點/秒）。
    let windDrift: Double
    /// 左右搖擺振幅（點）。
    let swayAmplitude: Double
    /// 左右搖擺頻率（弧度/秒）。
    let swayFrequency: Double
    /// 左右搖擺初始相位（弧度）。
    let swayPhase: Double
    /// 基礎不透明度。
    let baseOpacity: Double
    /// 閃爍速度（弧度/秒）。
    let twinkleSpeed: Double
    /// 閃爍初始相位（弧度）。
    let twinklePhase: Double
}

/// 可重現結果的偽亂數產生器（SplitMix64 演算法），用於產生一致的雪花分佈。
private struct SeededGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed
    }

    /// 產生下一個 64 位元無號整數亂數。
    mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// 產生介於 `[0, 1)` 區間的均勻分佈浮點數。
    mutating func nextUnit() -> Double {
        Double(nextUInt64() >> 11) / Double(1 << 53)
    }
}

#Preview {
    ZStack {
        Color(red: 0.08, green: 0.10, blue: 0.24)
            .ignoresSafeArea()
        SnowfallView()
            .ignoresSafeArea()
    }
}
