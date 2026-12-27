import SwiftUI

/// 繪製擬真的手捏雪球，具備立體球面光影、細緻粉雪質感、閃爍冰晶微光，
/// 以及連續的物理融化動畫（受重力下塌變形、濕潤反光、滴落融水、
/// 伴隨漣漪擴散的水窪與輕柔上升的水霧）。
struct RealisticSnowballView: View {
    /// 偵測系統是否開啟「減少動態效果」輔助使用設定。
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 正規化後的融化進度（範圍 `0...1`）：`0` 表示完全完整，`1` 表示完全融化。
    let meltProgress: Double
    /// 是否正處於融化動畫階段。
    let isMelting: Bool
    /// 封存於雪球內的煩惱文字；僅於融化期間顯示並逐漸模糊消散。
    let worryText: String?

    init(meltProgress: Double = 0, isMelting: Bool = false, worryText: String? = nil) {
        self.meltProgress = meltProgress
        self.isMelting = isMelting
        self.worryText = worryText
    }

    var body: some View {
        // 開啟「減少動態效果」且非融化狀態時暫停時間軸，以節省效能並符合輔助使用需求。
        TimelineView(.animation(paused: reduceMotion && !isMelting)) { timeline in
            let time = reduceMotion ? 0.0 : timeline.date.timeIntervalSinceReferenceDate
            let clampedProgress = min(max(meltProgress, 0.0), 1.0)
            let canvasSize = CGSize(width: 290, height: 270)
            let metrics = SnowballMetrics(
                size: canvasSize,
                progress: clampedProgress,
                isMelting: isMelting,
                time: time,
                reduceMotion: reduceMotion
            )

            ZStack {
                // 使用多圖層 Canvas 依序由遠到近繪製雪球與所有融化物理特效。
                Canvas { context, size in
                    let drawMetrics = SnowballMetrics(
                        size: size,
                        progress: clampedProgress,
                        isMelting: isMelting,
                        time: time,
                        reduceMotion: reduceMotion
                    )

                    drawAmbientAura(in: &context, metrics: drawMetrics)
                    drawPuddleAndShadow(in: &context, metrics: drawMetrics, time: time)

                    if drawMetrics.bodyOpacity > 0.005 && drawMetrics.radiusX > 1.5 && drawMetrics.radiusY > 1.5 {
                        drawSnowballBody(in: &context, metrics: drawMetrics, time: time)
                    }

                    if isMelting && !reduceMotion {
                        drawMeltDropletsAndRipples(in: &context, metrics: drawMetrics, time: time)
                        drawRisingMist(in: &context, metrics: drawMetrics, time: time)
                    } else if isMelting && reduceMotion {
                        // 開啟「減少動態效果」時，改以靜態水窪微光呈現融化狀態。
                        drawStaticMeltHighlight(in: &context, metrics: drawMetrics)
                    }
                }
                .frame(width: canvasSize.width, height: canvasSize.height)

                // 融化期間將煩惱文字浮印在雪球中心，隨融化進度縮小、下沉、模糊並漸隱。
                if let worryText, !worryText.isEmpty, isMelting {
                    let textFade = pow(max(0.0, 1.0 - clampedProgress * 1.15), 1.35)
                    let textScale = max(0.32, metrics.massScale * 0.96)
                    let verticalOffset = metrics.center.y - canvasSize.height * 0.5

                    Text(worryText)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(
                            Color(red: 0.14, green: 0.24, blue: 0.40)
                                .mix(
                                    with: Color(red: 0.34, green: 0.29, blue: 0.30),
                                    by: clampedProgress * 0.55,
                                    in: .perceptual
                                )
                        )
                        .shadow(color: .white.opacity(0.65 * textFade), radius: 3, x: 0, y: 0)
                        .multilineTextAlignment(.center)
                        .lineLimit(4)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: max(84, metrics.radiusX * 1.48))
                        .scaleEffect(textScale)
                        .blur(radius: clampedProgress * 4.5)
                        .opacity(textFade)
                        .offset(y: verticalOffset + clampedProgress * 4.0)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: canvasSize.width, height: canvasSize.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isMelting ? "正在融化的雪球" : "雪球")
    }

    // MARK: - 圖層 1：環境微光光暈

    /// 繪製雪球背後的柔和光暈；隨著融化進行，色調會從冷藍光漸變為暖金光。
    private func drawAmbientAura(in context: inout GraphicsContext, metrics: SnowballMetrics) {
        let p = metrics.progress
        let fadeOut = 1.0 - smoothstep(0.86, 1.0, p)
        guard fadeOut > 0.01 else { return }

        let warmth = isMelting ? smoothstep(0.12, 0.78, p) : 0.0
        let coolGlow = Color(red: 0.56, green: 0.80, blue: 0.98)
        let warmGlow = Color(red: 1.0, green: 0.78, blue: 0.54)
        let auraColor = coolGlow.mix(with: warmGlow, by: warmth, in: .perceptual)

        let auraRadius = max(metrics.radiusX, metrics.radiusY) * 1.65 + 24.0
        let auraCenter = CGPoint(x: metrics.center.x, y: metrics.center.y + 4.0)
        let rect = CGRect(
            x: auraCenter.x - auraRadius,
            y: auraCenter.y - auraRadius,
            width: auraRadius * 2.0,
            height: auraRadius * 2.0
        )

        let gradient = Gradient(stops: [
            .init(color: auraColor.opacity(0.24 * fadeOut), location: 0.0),
            .init(color: auraColor.opacity(0.11 * fadeOut), location: 0.48),
            .init(color: auraColor.opacity(0.0), location: 1.0)
        ])

        context.fill(
            Path(ellipseIn: rect),
            with: .radialGradient(gradient, center: auraCenter, startRadius: 4, endRadius: auraRadius)
        )
    }

    // MARK: - 圖層 2：地面投影與逐漸擴散的融水水窪

    /// 繪製雪球底部的柔和投影，以及融化過程中逐漸向外擴散、帶有雪球倒影與邊緣高光的水窪。
    private func drawPuddleAndShadow(in context: inout GraphicsContext, metrics: SnowballMetrics, time: TimeInterval) {
        let p = metrics.progress
        let cx = metrics.center.x
        let groundY = metrics.groundY

        // 雪球正下方的柔和投影。
        let shadowOpacity = (1.0 - smoothstep(0.82, 1.0, p)) * (isMelting ? 0.28 : 0.22)
        if shadowOpacity > 0.005 {
            let shadowRx = max(16.0, metrics.radiusX * 0.88)
            let shadowRy = max(5.0, shadowRx * 0.17)
            let shadowRect = CGRect(
                x: cx - shadowRx,
                y: groundY - shadowRy,
                width: shadowRx * 2.0,
                height: shadowRy * 2.0
            )
            let shadowGradient = Gradient(stops: [
                .init(color: Color.black.opacity(shadowOpacity), location: 0.0),
                .init(color: Color.black.opacity(shadowOpacity * 0.4), location: 0.55),
                .init(color: Color.black.opacity(0.0), location: 1.0)
            ])
            context.fill(
                Path(ellipseIn: shadowRect),
                with: .radialGradient(
                    shadowGradient,
                    center: CGPoint(x: cx, y: groundY),
                    startRadius: 2,
                    endRadius: shadowRx
                )
            )
        }

        // 融化期間在地面逐漸擴散並於尾聲蒸發淡出的融水水窪。
        guard isMelting, p > 0.008 else { return }

        let puddleGrowth = pow(min(1.0, p * 1.35), 0.52)
        let evaporationFade = 1.0 - smoothstep(0.88, 1.0, p)
        guard evaporationFade > 0.01 else { return }

        let puddleRx = 44.0 + 70.0 * puddleGrowth
        let puddleRy = 6.5 + 11.0 * puddleGrowth
        let puddlePath = organicPuddlePath(
            center: CGPoint(x: cx, y: groundY + 1.0),
            rx: puddleRx,
            ry: puddleRy,
            time: time,
            p: p
        )

        let warmth = smoothstep(0.15, 0.82, p)
        let puddleCenterColor = Color(red: 0.72, green: 0.88, blue: 0.99)
            .mix(with: Color(red: 0.96, green: 0.86, blue: 0.74), by: warmth * 0.55, in: .perceptual)
        let puddleMidColor = Color(red: 0.34, green: 0.54, blue: 0.78)
            .mix(with: Color(red: 0.52, green: 0.52, blue: 0.66), by: warmth * 0.45, in: .perceptual)
        let puddleEdgeColor = Color(red: 0.16, green: 0.30, blue: 0.52)

        // 半透明且具光澤感的水體底色。
        let waterGradient = Gradient(stops: [
            .init(color: puddleCenterColor.opacity(0.42 * evaporationFade), location: 0.0),
            .init(color: puddleMidColor.opacity(0.32 * evaporationFade), location: 0.58),
            .init(color: puddleEdgeColor.opacity(0.16 * evaporationFade), location: 0.92),
            .init(color: puddleEdgeColor.opacity(0.0), location: 1.0)
        ])

        context.drawLayer { layer in
            layer.clip(to: puddlePath)
            layer.fill(
                puddlePath,
                with: .radialGradient(
                    waterGradient,
                    center: CGPoint(x: cx - puddleRx * 0.14, y: groundY - puddleRy * 0.15),
                    startRadius: 2,
                    endRadius: puddleRx * 1.05
                )
            )

            // 映照在水面上的雪球柔和倒影。
            let reflectAlpha = 0.24 * evaporationFade * metrics.bodyOpacity
            if reflectAlpha > 0.01 {
                let reflectRx = metrics.radiusX * 0.72
                let reflectRy = max(4.0, puddleRy * 0.62)
                let reflectRect = CGRect(
                    x: cx - reflectRx,
                    y: groundY - reflectRy * 0.55,
                    width: reflectRx * 2.0,
                    height: reflectRy * 1.45
                )
                let reflectGradient = Gradient(stops: [
                    .init(color: Color.white.opacity(reflectAlpha), location: 0.0),
                    .init(color: Color(red: 0.80, green: 0.91, blue: 1.0).opacity(reflectAlpha * 0.35), location: 0.6),
                    .init(color: Color.white.opacity(0.0), location: 1.0)
                ])
                layer.fill(
                    Path(ellipseIn: reflectRect),
                    with: .radialGradient(
                        reflectGradient,
                        center: CGPoint(x: cx - reflectRx * 0.15, y: groundY + 1.0),
                        startRadius: 1,
                        endRadius: reflectRx
                    )
                )
            }
        }

        // 水窪外圍細緻的液面張力彎月高光邊緣。
        let rimGradient = Gradient(stops: [
            .init(color: Color.white.opacity(0.08 * evaporationFade), location: 0.0),
            .init(color: Color.white.opacity(0.38 * evaporationFade), location: 0.55),
            .init(color: Color(red: 0.85, green: 0.94, blue: 1.0).opacity(0.18 * evaporationFade), location: 1.0)
        ])
        context.stroke(
            puddlePath,
            with: .linearGradient(
                rimGradient,
                startPoint: CGPoint(x: cx, y: groundY - puddleRy),
                endPoint: CGPoint(x: cx, y: groundY + puddleRy)
            ),
            lineWidth: 1.0
        )
    }

    // MARK: - 圖層 3：擬真雪球本體、粉雪紋理與濕潤光澤

    /// 繪製雪球主體，包含 7 層光影與材質細節：主光源立體漸層、暖陽映照、環境反光、
    /// 粉雪柔霧斑塊、微細雪粒、濕潤高光與滑落水痕、以及冰晶閃爍微光。
    private func drawSnowballBody(in context: inout GraphicsContext, metrics: SnowballMetrics, time: TimeInterval) {
        let p = metrics.progress
        let bodyAlpha = metrics.bodyOpacity
        let cx = metrics.center.x
        let cy = metrics.center.y
        let rx = metrics.radiusX
        let ry = metrics.radiusY
        let maxR = max(rx, ry)

        let path = snowballPath(metrics: metrics, time: time)

        // 雪球乾燥結霜時在外緣加上柔和模糊白暈，營造蓬鬆粉雪的邊緣觸感。
        let frostiness = 1.0 - smoothstep(0.0, 0.45, p)
        if frostiness > 0.01 {
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 2.2))
                layer.stroke(
                    path,
                    with: .color(Color(red: 0.92, green: 0.96, blue: 1.0).opacity(0.42 * frostiness * bodyAlpha)),
                    lineWidth: 2.6
                )
            }
        }

        // 裁切於雪球輪廓內的立體著色：光影、粉雪層次、3D 雪粒、濕潤感與冰晶。
        context.drawLayer { layer in
            layer.opacity = bodyAlpha
            layer.clip(to: path)

            // 1) 主要 3D 球面光照漸層（左上方主光源）。
            let warmth = isMelting ? smoothstep(0.10, 0.82, p) : 0.0
            let keyCenter = CGPoint(x: cx - rx * 0.30, y: cy - ry * 0.34)

            let highlightColor = Color.white
                .mix(with: Color(red: 1.0, green: 0.98, blue: 0.94), by: warmth * 0.6, in: .perceptual)
            let litSnowColor = Color(red: 0.94, green: 0.97, blue: 1.0)
                .mix(with: Color(red: 0.94, green: 0.95, blue: 0.98), by: warmth * 0.5, in: .perceptual)
            let midSnowColor = Color(red: 0.82, green: 0.89, blue: 0.96)
                .mix(with: Color(red: 0.78, green: 0.85, blue: 0.93), by: warmth * 0.55, in: .perceptual)
            let shadowSnowColor = Color(red: 0.58, green: 0.70, blue: 0.85)
                .mix(with: Color(red: 0.54, green: 0.65, blue: 0.79), by: warmth * 0.5, in: .perceptual)
            let deepShadowColor = Color(red: 0.35, green: 0.47, blue: 0.66)
                .mix(with: Color(red: 0.36, green: 0.45, blue: 0.60), by: warmth * 0.5, in: .perceptual)

            let sphereGradient = Gradient(stops: [
                .init(color: highlightColor, location: 0.0),
                .init(color: litSnowColor, location: 0.26),
                .init(color: midSnowColor, location: 0.56),
                .init(color: shadowSnowColor, location: 0.81),
                .init(color: deepShadowColor, location: 1.0)
            ])

            layer.fill(
                path,
                with: .radialGradient(
                    sphereGradient,
                    center: keyCenter,
                    startRadius: maxR * 0.04,
                    endRadius: maxR * 1.48
                )
            )

            // 2) 融化期間疊加輕柔的暖陽光暈（傳遞療癒暖意，同時保留真實雪質感）。
            if isMelting && warmth > 0.01 {
                let warmWashCenter = CGPoint(x: cx - rx * 0.18, y: cy - ry * 0.42)
                let warmWashOpacity = 0.24 * sin(min(1.0, p) * .pi * 0.88)
                let warmWash = Gradient(stops: [
                    .init(color: Color(red: 1.0, green: 0.87, blue: 0.66).opacity(warmWashOpacity), location: 0.0),
                    .init(color: Color(red: 1.0, green: 0.80, blue: 0.58).opacity(warmWashOpacity * 0.45), location: 0.52),
                    .init(color: Color(red: 1.0, green: 0.76, blue: 0.54).opacity(0.0), location: 1.0)
                ])
                layer.fill(
                    path,
                    with: .radialGradient(
                        warmWash,
                        center: warmWashCenter,
                        startRadius: 2,
                        endRadius: maxR * 1.3
                    )
                )
            }

            // 3) 右下邊緣的次表面環境反光，強化球體的立體體積感。
            let bounceColor = Color(red: 0.64, green: 0.85, blue: 0.98)
                .mix(with: Color(red: 0.96, green: 0.82, blue: 0.68), by: warmth * 0.5, in: .perceptual)
            let bounceCenter = CGPoint(x: cx + rx * 0.58, y: cy + ry * 0.52)
            let bounceGradient = Gradient(stops: [
                .init(color: bounceColor.opacity(0.28), location: 0.0),
                .init(color: bounceColor.opacity(0.10), location: 0.45),
                .init(color: bounceColor.opacity(0.0), location: 1.0)
            ])
            layer.fill(
                path,
                with: .radialGradient(
                    bounceGradient,
                    center: bounceCenter,
                    startRadius: 1,
                    endRadius: maxR * 0.9
                )
            )

            // 4) 絲絨般柔和的雪地明暗斑塊（呈現自然平滑的起伏，不顯粗糙）。
            let dryTextureStrength = 1.0 - 0.72 * p
            if dryTextureStrength > 0.05 {
                for patch in Self.snowPatches {
                    let px = cx + patch.nx * rx
                    let py = cy + patch.ny * ry
                    let pr = patch.radius * maxR * 0.34
                    let patchRect = CGRect(x: px - pr, y: py - pr, width: pr * 2.0, height: pr * 2.0)

                    let patchColor: Color = patch.isLight
                        ? Color.white
                        : Color(red: 0.62, green: 0.74, blue: 0.90)
                    let peakOpacity = (patch.isLight ? 0.065 : 0.045) * patch.strength * dryTextureStrength
                    let patchGradient = Gradient(stops: [
                        .init(color: patchColor.opacity(peakOpacity), location: 0.0),
                        .init(color: patchColor.opacity(peakOpacity * 0.35), location: 0.55),
                        .init(color: patchColor.opacity(0.0), location: 1.0)
                    ])
                    layer.fill(
                        Path(ellipseIn: patchRect),
                        with: .radialGradient(
                            patchGradient,
                            center: CGPoint(x: px, y: py),
                            startRadius: 0,
                            endRadius: pr
                        )
                    )
                }
            }

            // 5) 極細緻的粉雪微粒反光（依半球法向量與光線夾角決定亮度，避免粗糙顆粒感）。
            let grainStrength = 1.0 - 0.68 * p
            if grainStrength > 0.06 {
                for grain in Self.snowGrains {
                    let px = cx + grain.nx * rx * 0.94
                    let py = cy + grain.ny * ry * 0.94
                    let baseSize = grain.radius * (rx / 96.0)
                    guard baseSize > 0.2 else { continue }

                    // 靠近球體邊緣（nz 較小）的顆粒依透視比例略為壓扁。
                    let w = baseSize * (0.65 + 0.35 * grain.nz)
                    let h = baseSize * (0.72 + 0.28 * grain.nz)
                    let rect = CGRect(x: px - w, y: py - h, width: w * 2.0, height: h * 2.0)

                    let alpha = (0.05 + 0.11 * grain.ndotl) * grain.intensity * grainStrength
                    layer.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(alpha)))
                }
            }

            // 6) 融化期間的濕潤表面水光與向下滑落的融水細流。
            let wetness = isMelting ? smoothstep(0.03, 0.28, p) * (1.0 - smoothstep(0.84, 1.0, p)) : 0.0
            if wetness > 0.01 {
                // 雪球左上方受光面的濕潤鏡面高光。
                let sheenCenter = CGPoint(x: cx - rx * 0.28, y: cy - ry * 0.34)
                let sheenRx = rx * 0.44
                let sheenRy = ry * 0.24
                let sheenRect = CGRect(
                    x: sheenCenter.x - sheenRx,
                    y: sheenCenter.y - sheenRy,
                    width: sheenRx * 2.0,
                    height: sheenRy * 2.0
                )
                layer.drawLayer { sheenLayer in
                    sheenLayer.translateBy(x: sheenCenter.x, y: sheenCenter.y)
                    sheenLayer.rotate(by: .degrees(-26))
                    sheenLayer.translateBy(x: -sheenCenter.x, y: -sheenCenter.y)
                    let sheenGradient = Gradient(stops: [
                        .init(color: Color.white.opacity(0.46 * wetness), location: 0.0),
                        .init(color: Color.white.opacity(0.16 * wetness), location: 0.55),
                        .init(color: Color.white.opacity(0.0), location: 1.0)
                    ])
                    sheenLayer.fill(
                        Path(ellipseIn: sheenRect),
                        with: .radialGradient(
                            sheenGradient,
                            center: sheenCenter,
                            startRadius: 1,
                            endRadius: sheenRx
                        )
                    )
                }

                // 沿著雪球表面向下滑落的半透明細微水痕。
                if !reduceMotion {
                    for streak in Self.meltStreaks {
                        let phase = positiveModulo(time / streak.period + streak.phaseOffset, 1.0)
                        let xPos = cx + streak.normalizedX * rx * 0.78
                        let maxLocalY = sqrt(max(0.05, 1.0 - streak.normalizedX * streak.normalizedX * 0.65))
                        let startY = cy - ry * 0.15 * maxLocalY
                        let endY = cy + ry * 0.94 * maxLocalY
                        let currentY = startY + (endY - startY) * phase
                        let streakHeight = max(6.0, ry * 0.24 * sin(phase * .pi))
                        let streakAlpha = 0.24 * wetness * sin(phase * .pi)

                        guard streakAlpha > 0.01 else { continue }

                        let streakRect = CGRect(
                            x: xPos - 1.3,
                            y: currentY - streakHeight * 0.5,
                            width: 2.6,
                            height: streakHeight
                        )
                        let streakGradient = Gradient(stops: [
                            .init(color: Color.white.opacity(0.0), location: 0.0),
                            .init(color: Color.white.opacity(streakAlpha), location: 0.65),
                            .init(color: Color(red: 0.78, green: 0.91, blue: 1.0).opacity(streakAlpha * 0.7), location: 1.0)
                        ])
                        layer.fill(
                            Path(ellipseIn: streakRect),
                            with: .linearGradient(
                                streakGradient,
                                startPoint: CGPoint(x: xPos, y: streakRect.minY),
                                endPoint: CGPoint(x: xPos, y: streakRect.maxY)
                            )
                        )
                    }
                }

                // 雪球底部浸在水窪中的濕潤接觸暗部（Ambient Occlusion）。
                let baseGradient = Gradient(stops: [
                    .init(color: Color(red: 0.22, green: 0.36, blue: 0.58).opacity(0.0), location: 0.0),
                    .init(color: Color(red: 0.22, green: 0.36, blue: 0.58).opacity(0.32 * wetness), location: 1.0)
                ])
                layer.fill(
                    path,
                    with: .linearGradient(
                        baseGradient,
                        startPoint: CGPoint(x: cx, y: cy + ry * 0.55),
                        endPoint: CGPoint(x: cx, y: cy + ry * 1.05)
                    )
                )
            }

            // 7) 受光雪面上細緻閃爍的冰晶微光。
            let crystalVisibility = 1.0 - smoothstep(0.35, 0.88, p)
            if crystalVisibility > 0.02 {
                for crystal in Self.iceCrystals {
                    let rawWave = sin(time * crystal.twinkleSpeed + crystal.twinklePhase)
                    let twinkle = pow(max(0.0, rawWave), 5.0)
                    let staticBase = reduceMotion ? 0.45 : 0.10
                    let alpha = (staticBase + 0.85 * twinkle) * crystalVisibility
                    guard alpha > 0.08 else { continue }

                    let px = cx + crystal.nx * rx * 0.86
                    let py = cy + crystal.ny * ry * 0.86
                    let size = crystal.size * (0.7 + 0.5 * twinkle) * (rx / 96.0)
                    drawCrystalSparkle(in: &layer, at: CGPoint(x: px, y: py), size: size, opacity: alpha)
                }
            }
        }

        // 細緻外輪廓描邊：完整時呈現絲絨雪緣，融化時轉為水潤邊緣高光。
        let rimStrokeColor = Color.white.opacity((0.34 * frostiness + 0.26 * (1.0 - frostiness)) * bodyAlpha)
        context.stroke(
            path,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: rimStrokeColor, location: 0.0),
                    .init(color: Color(red: 0.72, green: 0.86, blue: 0.99).opacity(0.14 * bodyAlpha), location: 0.65),
                    .init(color: Color.white.opacity(0.22 * bodyAlpha), location: 1.0)
                ]),
                startPoint: CGPoint(x: cx - rx * 0.7, y: cy - ry * 0.8),
                endPoint: CGPoint(x: cx + rx * 0.7, y: cy + ry * 0.8)
            ),
            lineWidth: 1.0
        )
    }

    // MARK: - 圖層 4：滴落的融水水珠與水窪漣漪

    /// 繪製由雪球下緣發射的水滴三階段循環動畫：凝聚脹大 → 脫落重力下墜 → 激起同心圓水波。
    private func drawMeltDropletsAndRipples(
        in context: inout GraphicsContext,
        metrics: SnowballMetrics,
        time: TimeInterval
    ) {
        let p = metrics.progress
        let activeEnvelope = smoothstep(0.015, 0.10, p) * (1.0 - smoothstep(0.84, 0.96, p))
        guard activeEnvelope > 0.01 else { return }

        let cx = metrics.center.x
        let groundY = metrics.groundY

        for emitter in Self.dripEmitters {
            guard p >= emitter.minProgress else { continue }

            let cycle = positiveModulo(time / emitter.period + emitter.phaseOffset, 1.0)
            let localAngle = emitter.angle
            let attachPoint = snowballBoundaryPoint(angle: localAngle, metrics: metrics, time: time)

            // 確保水滴距離水窪表面始終保有可視的下墜空間。
            let impactY = groundY + emitter.puddleYOffset
            let startY = min(attachPoint.y, impactY - 12.0)
            let dropX = attachPoint.x

            let formEnd = 0.38
            let fallEnd = 0.68

            if cycle < formEnd {
                // 階段 1：水珠在雪球濕潤下緣緩慢聚集並下垂變大。
                let t = cycle / formEnd
                let eased = t * t * (3.0 - 2.0 * t)
                let r = (1.6 + 2.6 * eased) * emitter.sizeScale * (0.55 + 0.45 * metrics.massScale)
                let sag = eased * 5.2
                drawWaterDroplet(
                    in: &context,
                    at: CGPoint(x: dropX, y: startY + sag),
                    radius: r,
                    elongation: 1.15 + 0.45 * eased,
                    opacity: 0.85 * activeEnvelope * eased
                )
            } else if cycle < fallEnd {
                // 階段 2：水珠脫離雪球並受重力加速向下滴落。
                let t = (cycle - formEnd) / (fallEnd - formEnd)
                let fallY = startY + 5.2 + (impactY - (startY + 5.2)) * (t * t)
                let r = 3.2 * emitter.sizeScale * (0.55 + 0.45 * metrics.massScale)
                drawWaterDroplet(
                    in: &context,
                    at: CGPoint(x: dropX, y: fallY),
                    radius: r,
                    elongation: 1.45 + 0.55 * t,
                    opacity: 0.88 * activeEnvelope
                )
            } else {
                // 階段 3：水滴落入水窪後向外擴散的同心圓漣漪。
                let t = (cycle - fallEnd) / (1.0 - fallEnd)
                let easeOut = 1.0 - pow(1.0 - t, 2.2)
                let rippleAlpha = (1.0 - t) * 0.46 * activeEnvelope

                let rippleRx = 3.0 + (22.0 + 14.0 * emitter.sizeScale) * easeOut
                let rippleRy = rippleRx * 0.24
                let rippleRect = CGRect(
                    x: dropX - rippleRx,
                    y: impactY - rippleRy,
                    width: rippleRx * 2.0,
                    height: rippleRy * 2.0
                )

                context.stroke(
                    Path(ellipseIn: rippleRect),
                    with: .color(Color(red: 0.86, green: 0.95, blue: 1.0).opacity(rippleAlpha)),
                    lineWidth: max(0.6, 1.3 * (1.0 - t))
                )

                // 緊接在後的第二圈細緻內層漣漪。
                if t > 0.18 {
                    let innerT = (t - 0.18) / 0.82
                    let innerEase = 1.0 - pow(1.0 - innerT, 2.0)
                    let innerRx = 2.0 + 13.0 * innerEase
                    let innerRy = innerRx * 0.24
                    let innerRect = CGRect(
                        x: dropX - innerRx,
                        y: impactY - innerRy,
                        width: innerRx * 2.0,
                        height: innerRy * 2.0
                    )
                    context.stroke(
                        Path(ellipseIn: innerRect),
                        with: .color(Color.white.opacity((1.0 - innerT) * 0.24 * activeEnvelope)),
                        lineWidth: 0.75
                    )
                }
            }
        }

        // 融化中後期在中心位置補充細微波紋，呈現殘雪持續消融的質感。
        if p > 0.35 && p < 0.90 {
            let extraCycle = positiveModulo(time / 1.9 + 0.37, 1.0)
            if extraCycle > 0.65 {
                let t = (extraCycle - 0.65) / 0.35
                let rx = 4.0 + 28.0 * (1.0 - pow(1.0 - t, 2.0))
                let ry = rx * 0.23
                let rect = CGRect(x: cx - rx, y: groundY - ry, width: rx * 2.0, height: ry * 2.0)
                context.stroke(
                    Path(ellipseIn: rect),
                    with: .color(Color.white.opacity((1.0 - t) * 0.26 * activeEnvelope)),
                    lineWidth: 0.9
                )
            }
        }
    }

    // MARK: - 圖層 5：輕柔上升的融雪薄霧／水氣

    /// 繪製從融化雪球表面緩緩升起、左右輕輕搖曳並消散的半透明薄霧粒子。
    private func drawRisingMist(in context: inout GraphicsContext, metrics: SnowballMetrics, time: TimeInterval) {
        let p = metrics.progress
        let mistEnvelope = smoothstep(0.05, 0.22, p) * (1.0 - smoothstep(0.90, 1.0, p))
        guard mistEnvelope > 0.01 else { return }

        let cx = metrics.center.x
        let baseY = metrics.center.y - metrics.radiusY * 0.25

        for wisp in Self.mistWisps {
            let phase = positiveModulo(time / wisp.period + wisp.phaseOffset, 1.0)
            let fade = sin(phase * .pi)
            let alpha = 0.085 * fade * mistEnvelope
            guard alpha > 0.004 else { continue }

            let spreadX = max(24.0, metrics.radiusX * 0.85)
            let sway = sin(phase * .pi * 2.2 + wisp.swayPhase) * wisp.swayAmplitude
            let px = cx + wisp.normalizedX * spreadX + sway
            let py = baseY - phase * wisp.riseHeight

            let wispRadius = wisp.radius * (0.75 + 0.85 * phase)
            let rect = CGRect(
                x: px - wispRadius,
                y: py - wispRadius * 0.85,
                width: wispRadius * 2.0,
                height: wispRadius * 1.7
            )

            let wispColor = Color(red: 0.90, green: 0.95, blue: 1.0)
                .mix(with: Color(red: 1.0, green: 0.93, blue: 0.84), by: p * 0.5, in: .perceptual)

            let gradient = Gradient(stops: [
                .init(color: wispColor.opacity(alpha), location: 0.0),
                .init(color: wispColor.opacity(alpha * 0.35), location: 0.55),
                .init(color: wispColor.opacity(0.0), location: 1.0)
            ])

            context.fill(
                Path(ellipseIn: rect),
                with: .radialGradient(
                    gradient,
                    center: CGPoint(x: px, y: py),
                    startRadius: 1,
                    endRadius: wispRadius
                )
            )
        }
    }

    /// 於「減少動態效果」模式下繪製靜態的水面微光外框，取代動態水滴與水霧。
    private func drawStaticMeltHighlight(in context: inout GraphicsContext, metrics: SnowballMetrics) {
        let p = metrics.progress
        guard p > 0.05 && p < 0.94 else { return }
        let alpha = 0.25 * (1.0 - smoothstep(0.85, 0.96, p))
        let rx = 20.0 + 38.0 * p
        let ry = rx * 0.22
        let rect = CGRect(
            x: metrics.center.x - rx,
            y: metrics.groundY - ry,
            width: rx * 2.0,
            height: ry * 2.0
        )
        context.stroke(
            Path(ellipseIn: rect),
            with: .color(Color.white.opacity(alpha)),
            lineWidth: 0.9
        )
    }

    // MARK: - 形狀與粒子繪製輔助函式

    /// 繪製一顆淚滴狀的晶瑩水珠，內部包含放射狀折射漸層與左上角針尖亮點。
    private func drawWaterDroplet(
        in context: inout GraphicsContext,
        at tipCenter: CGPoint,
        radius: Double,
        elongation: Double,
        opacity: Double
    ) {
        guard radius > 0.4, opacity > 0.01 else { return }

        let w = radius
        let h = radius * elongation

        // 淚滴貝茲曲線路徑：上方收尖、下方圓潤飽滿。
        var drop = Path()
        let top = CGPoint(x: tipCenter.x, y: tipCenter.y - h * 1.15)
        let bottom = CGPoint(x: tipCenter.x, y: tipCenter.y + h * 0.65)
        drop.move(to: top)
        drop.addCurve(
            to: bottom,
            control1: CGPoint(x: tipCenter.x + w * 0.85, y: tipCenter.y - h * 0.2),
            control2: CGPoint(x: tipCenter.x + w * 1.18, y: tipCenter.y + h * 0.62)
        )
        drop.addCurve(
            to: top,
            control1: CGPoint(x: tipCenter.x - w * 1.18, y: tipCenter.y + h * 0.62),
            control2: CGPoint(x: tipCenter.x - w * 0.85, y: tipCenter.y - h * 0.2)
        )
        drop.closeSubpath()

        let gradient = Gradient(stops: [
            .init(color: Color.white.opacity(0.92 * opacity), location: 0.0),
            .init(color: Color(red: 0.78, green: 0.91, blue: 1.0).opacity(0.68 * opacity), location: 0.55),
            .init(color: Color(red: 0.48, green: 0.70, blue: 0.92).opacity(0.42 * opacity), location: 1.0)
        ])

        context.fill(
            drop,
            with: .radialGradient(
                gradient,
                center: CGPoint(x: tipCenter.x - w * 0.25, y: tipCenter.y + h * 0.05),
                startRadius: 0.2,
                endRadius: max(w, h) * 1.25
            )
        )

        // 水珠內部晶亮的鏡面反光小點。
        let dotR = max(0.55, w * 0.28)
        let dotRect = CGRect(
            x: tipCenter.x - w * 0.34 - dotR,
            y: tipCenter.y + h * 0.05 - dotR,
            width: dotR * 2.0,
            height: dotR * 2.0
        )
        context.fill(Path(ellipseIn: dotRect), with: .color(Color.white.opacity(0.95 * opacity)))
    }

    /// 繪製冰晶表面的細緻十字星芒反光。
    private func drawCrystalSparkle(
        in context: inout GraphicsContext,
        at point: CGPoint,
        size: Double,
        opacity: Double
    ) {
        guard size > 0.3 else { return }

        // 柔和的中心核心亮點。
        let coreR = size * 0.55
        let coreRect = CGRect(x: point.x - coreR, y: point.y - coreR, width: coreR * 2.0, height: coreR * 2.0)
        context.fill(Path(ellipseIn: coreRect), with: .color(Color.white.opacity(opacity * 0.9)))

        // 細緻的四角星芒光束。
        var star = Path()
        star.move(to: CGPoint(x: point.x - size * 1.4, y: point.y))
        star.addLine(to: CGPoint(x: point.x + size * 1.4, y: point.y))
        star.move(to: CGPoint(x: point.x, y: point.y - size * 1.4))
        star.addLine(to: CGPoint(x: point.x, y: point.y + size * 1.4))

        context.stroke(
            star,
            with: .color(Color.white.opacity(opacity * 0.75)),
            lineWidth: max(0.55, size * 0.22)
        )
    }

    /// 計算圓滑雪球輪廓上對應角度 `angle`（弧度）的邊界座標點。
    private func snowballBoundaryPoint(
        angle: Double,
        metrics: SnowballMetrics,
        time: TimeInterval
    ) -> CGPoint {
        let p = metrics.progress
        let sinA = sin(angle)
        let cosA = cos(angle)

        let localX = cosA * metrics.radiusX
        var localY = sinA * metrics.radiusY

        // 維持乾淨柔順的球體輪廓，同時在融化期間讓底部微微壓平貼合水窪。
        if isMelting && sinA > 0.62 {
            let flattenT = (sinA - 0.62) / 0.38
            let flattenFactor = 1.0 - flattenT * flattenT * p * 0.16
            localY *= flattenFactor
        }

        return CGPoint(x: metrics.center.x + localX, y: metrics.center.y + localY)
    }

    /// 產生乾淨的球體輪廓路徑：未融化時為標準正圓，融化時為底部微扁的柔順圓丘。
    private func snowballPath(metrics: SnowballMetrics, time: TimeInterval) -> Path {
        if !isMelting {
            let rect = CGRect(
                x: metrics.center.x - metrics.radiusX,
                y: metrics.center.y - metrics.radiusY,
                width: metrics.radiusX * 2.0,
                height: metrics.radiusY * 2.0
            )
            return Path(ellipseIn: rect)
        }

        let sampleCount = 72
        var points: [CGPoint] = []
        points.reserveCapacity(sampleCount)

        for i in 0..<sampleCount {
            let angle = (Double(i) / Double(sampleCount)) * .pi * 2.0
            points.append(snowballBoundaryPoint(angle: angle, metrics: metrics, time: time))
        }

        return closedSmoothPath(through: points)
    }

    /// 產生帶有自然有機波浪邊緣的封閉水窪路徑。
    private func organicPuddlePath(
        center: CGPoint,
        rx: Double,
        ry: Double,
        time: TimeInterval,
        p: Double
    ) -> Path {
        let sampleCount = 40
        var points: [CGPoint] = []
        points.reserveCapacity(sampleCount)

        for i in 0..<sampleCount {
            let angle = (Double(i) / Double(sampleCount)) * .pi * 2.0
            let wave =
                sin(angle * 3.0 + 0.8) * 0.055 +
                sin(angle * 5.0 - 1.4 + time * 0.25) * 0.025 +
                cos(angle * 2.0 + 0.3) * 0.035 * p
            let scale = 1.0 + wave
            let x = center.x + cos(angle) * rx * scale
            let y = center.y + sin(angle) * ry * scale
            points.append(CGPoint(x: x, y: y))
        }

        return closedSmoothPath(through: points)
    }

    /// 使用相鄰點中點搭配二次貝茲曲線，將點陣列串接成滑順的封閉路徑。
    private func closedSmoothPath(through points: [CGPoint]) -> Path {
        var path = Path()
        guard points.count >= 3 else { return path }

        let firstMid = midpoint(points[points.count - 1], points[0])
        path.move(to: firstMid)

        for i in 0..<points.count {
            let current = points[i]
            let next = points[(i + 1) % points.count]
            path.addQuadCurve(to: midpoint(current, next), control: current)
        }

        path.closeSubpath()
        return path
    }

    /// 計算兩個 `CGPoint` 之間的中點座標。
    private func midpoint(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
        CGPoint(x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5)
    }

    /// 三次赫密特平滑階梯插值函式（Hermite Smoothstep），將 `edge0...edge1` 區間平滑映射至 `0...1`。
    private func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let t = min(max((x - edge0) / (edge1 - edge0), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)
    }

    /// 保證回傳非負值的浮點數取餘運算（範圍為 `0..<divisor`）。
    private func positiveModulo(_ value: Double, _ divisor: Double) -> Double {
        let remainder = value.truncatingRemainder(dividingBy: divisor)
        return remainder >= 0 ? remainder : remainder + divisor
    }

    // MARK: - 固定種子預先計算的程序化素材資料

    /// 預先以黃金角螺旋分佈產生的雪面柔和明暗斑塊。
    private static let snowPatches: [SnowPatch] = {
        var rng = SnowballRNG(seed: 0xC10B_5A01)
        let count = 14
        let goldenAngle = Double.pi * (3.0 - sqrt(5.0))

        return (0..<count).map { index in
            let r = sqrt((Double(index) + 0.5) / Double(count)) * 0.72
            let theta = Double(index) * goldenAngle + (rng.nextUnit() - 0.5) * 0.35
            return SnowPatch(
                nx: cos(theta) * r,
                ny: sin(theta) * r,
                radius: 0.75 + 0.65 * rng.nextUnit(),
                strength: 0.55 + 0.45 * rng.nextUnit(),
                isLight: index % 2 == 0
            )
        }
    }()

    /// 預先產生的 3D 半球表面細微粉雪粒子，內含與左上方主光源的內積受光值（`ndotl`）。
    private static let snowGrains: [SnowGrain] = {
        var rng = SnowballRNG(seed: 0x6AA1_5A02)
        // 3D 半球上的左上方主光源方向向量。
        let lx = -0.46
        let ly = -0.52
        let lz = 0.72

        return (0..<110).map { _ in
            let nz = 0.25 + 0.75 * rng.nextUnit()
            let radial = sqrt(max(0.0, 1.0 - nz * nz))
            let angle = rng.nextUnit() * .pi * 2.0
            let nx = cos(angle) * radial
            let ny = sin(angle) * radial
            let ndotl = max(0.0, min(1.0, nx * lx + ny * ly + nz * lz))

            return SnowGrain(
                nx: nx,
                ny: ny,
                nz: nz,
                radius: 0.40 + 0.52 * pow(rng.nextUnit(), 1.6),
                ndotl: ndotl,
                intensity: 0.45 + 0.55 * rng.nextUnit()
            )
        }
    }()

    /// 預先篩選位於受光區（`ndotl > 0.48`）的 10 顆閃爍冰晶位置。
    private static let iceCrystals: [IceCrystal] = {
        var rng = SnowballRNG(seed: 0x1CE0_5A03)
        var crystals: [IceCrystal] = []
        let lx = -0.46
        let ly = -0.52
        let lz = 0.72

        while crystals.count < 10 {
            let nz = 0.38 + 0.62 * rng.nextUnit()
            let radial = sqrt(max(0.0, 1.0 - nz * nz))
            let angle = rng.nextUnit() * .pi * 2.0
            let nx = cos(angle) * radial
            let ny = sin(angle) * radial
            let ndotl = nx * lx + ny * ly + nz * lz

            if ndotl > 0.48 {
                crystals.append(
                    IceCrystal(
                        nx: nx,
                        ny: ny,
                        size: 1.1 + 1.1 * rng.nextUnit(),
                        twinkleSpeed: 1.0 + 1.6 * rng.nextUnit(),
                        twinklePhase: rng.nextUnit() * .pi * 2.0
                    )
                )
            }
        }
        return crystals
    }()

    /// 分佈於雪球下緣弧面的 6 組水滴發射點，各自擁有錯開的週期與相位。
    private static let dripEmitters: [DripEmitter] = [
        DripEmitter(angle: .pi * 0.28, period: 1.85, phaseOffset: 0.12, sizeScale: 0.90, minProgress: 0.05, puddleYOffset: 1.5),
        DripEmitter(angle: .pi * 0.36, period: 1.62, phaseOffset: 0.58, sizeScale: 1.06, minProgress: 0.02, puddleYOffset: 3.0),
        DripEmitter(angle: .pi * 0.45, period: 2.10, phaseOffset: 0.84, sizeScale: 0.96, minProgress: 0.04, puddleYOffset: 4.0),
        DripEmitter(angle: .pi * 0.56, period: 1.74, phaseOffset: 0.31, sizeScale: 1.02, minProgress: 0.03, puddleYOffset: 3.5),
        DripEmitter(angle: .pi * 0.65, period: 2.28, phaseOffset: 0.69, sizeScale: 0.92, minProgress: 0.06, puddleYOffset: 2.2),
        DripEmitter(angle: .pi * 0.72, period: 1.95, phaseOffset: 0.03, sizeScale: 0.86, minProgress: 0.07, puddleYOffset: 1.2)
    ]

    /// 沿著雪球表面滑落的 5 條垂直融水細痕參數。
    private static let meltStreaks: [MeltStreak] = [
        MeltStreak(normalizedX: -0.58, period: 2.9, phaseOffset: 0.10),
        MeltStreak(normalizedX: -0.26, period: 2.4, phaseOffset: 0.52),
        MeltStreak(normalizedX: 0.06, period: 3.2, phaseOffset: 0.81),
        MeltStreak(normalizedX: 0.34, period: 2.6, phaseOffset: 0.28),
        MeltStreak(normalizedX: 0.60, period: 3.0, phaseOffset: 0.66)
    ]

    /// 預先產生的 10 團上升薄霧粒子屬性。
    private static let mistWisps: [MistWisp] = {
        var rng = SnowballRNG(seed: 0x057E_5A05)
        return (0..<10).map { _ in
            MistWisp(
                normalizedX: (rng.nextUnit() - 0.5) * 1.7,
                period: 3.4 + 2.0 * rng.nextUnit(),
                phaseOffset: rng.nextUnit(),
                riseHeight: 48.0 + 36.0 * rng.nextUnit(),
                radius: 16.0 + 14.0 * rng.nextUnit(),
                swayAmplitude: 5.0 + 8.0 * rng.nextUnit(),
                swayPhase: rng.nextUnit() * .pi * 2.0
            )
        }
    }()
}

// MARK: - 幾何計算與程序化粒子資料模型

/// 根據畫布尺寸、融化進度與時間計算出的雪球即時幾何尺寸與透明度資訊。
private struct SnowballMetrics {
    /// 雪球中心座標。
    let center: CGPoint
    /// 雪球水平半徑（融化下塌時相對較寬）。
    let radiusX: Double
    /// 雪球垂直半徑（融化下塌時相對較矮）。
    let radiusY: Double
    /// 地面與水窪所在的基準 Y 座標。
    let groundY: Double
    /// 正規化融化進度（`0...1`）。
    let progress: Double
    /// 剩餘體積對應的整體縮放比例。
    let massScale: Double
    /// 雪球本體不透明度（於最後 13% 進度柔順淡出）。
    let bodyOpacity: Double

    init(
        size: CGSize,
        progress: Double,
        isMelting: Bool,
        time: TimeInterval,
        reduceMotion: Bool
    ) {
        self.progress = progress
        let baseRadius = min(size.width, size.height) * 0.355
        self.groundY = size.height * 0.80

        if !isMelting {
            self.massScale = 1.0
            self.radiusX = baseRadius
            self.radiusY = baseRadius
            self.bodyOpacity = 1.0
            // 待機狀態下輕微上下漂浮，營造靜謐呼吸感。
            let bob = reduceMotion ? 0.0 : sin(time * 0.95) * 3.0
            self.center = CGPoint(
                x: size.width * 0.5,
                y: groundY - baseRadius - 12.0 + bob
            )
        } else {
            // 模擬真實雪球體積平滑縮小，同時確保在整個倒數過程中始終維持清楚可見。
            let remainingMass = max(0.0, 1.0 - progress * 0.92)
            let scale = pow(remainingMass, 0.72)
            self.massScale = scale

            // 隨著雪球融化，受重力影響微微下塌成為略寬、較低的圓丘狀。
            let slump = sin(min(progress, 0.95) * .pi) * 0.14 + progress * 0.14
            self.radiusX = baseRadius * scale * (1.0 + slump * 0.42)
            self.radiusY = baseRadius * scale * (1.0 - slump * 0.52)

            // 平順沉降至融水表面，並確保在 p = 0 時與未融化的初始高度無縫銜接。
            let initialSettle = 7.0 * pow(max(0.0, 1.0 - progress / 0.07), 2.0)
            let wetClearance = 5.0 * (1.0 - progress)
            self.center = CGPoint(
                x: size.width * 0.5,
                y: groundY - radiusY - initialSettle - wetClearance
            )

            let fadeT = min(max((progress - 0.87) / 0.13, 0.0), 1.0)
            self.bodyOpacity = 1.0 - fadeT * fadeT * (3.0 - 2.0 * fadeT)
        }
    }
}

/// 雪面柔和明暗斑塊的資料結構。
private struct SnowPatch: Sendable {
    let nx: Double
    let ny: Double
    let radius: Double
    let strength: Double
    let isLight: Bool
}

/// 3D 半球表面細微粉雪粒子的資料結構。
private struct SnowGrain: Sendable {
    let nx: Double
    let ny: Double
    let nz: Double
    let radius: Double
    let ndotl: Double
    let intensity: Double
}

/// 受光雪面閃爍冰晶的資料結構。
private struct IceCrystal: Sendable {
    let nx: Double
    let ny: Double
    let size: Double
    let twinkleSpeed: Double
    let twinklePhase: Double
}

/// 雪球下緣滴水發射器的參數結構。
private struct DripEmitter: Sendable {
    let angle: Double
    let period: Double
    let phaseOffset: Double
    let sizeScale: Double
    let minProgress: Double
    let puddleYOffset: Double
}

/// 雪球表面下滑融水細痕的參數結構。
private struct MeltStreak: Sendable {
    let normalizedX: Double
    let period: Double
    let phaseOffset: Double
}

/// 上升融雪水霧粒子的參數結構。
private struct MistWisp: Sendable {
    let normalizedX: Double
    let period: Double
    let phaseOffset: Double
    let riseHeight: Double
    let radius: Double
    let swayAmplitude: Double
    let swayPhase: Double
}

/// 可重現結果的偽亂數產生器（SplitMix64 演算法），用於產生一致的雪球紋理與粒子分佈。
private struct SnowballRNG {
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

#Preview("Intact Snowball") {
    ZStack {
        Color(red: 0.11, green: 0.14, blue: 0.32)
            .ignoresSafeArea()
        RealisticSnowballView(meltProgress: 0, isMelting: false)
    }
}

#Preview("Melting Snowball (45%)") {
    ZStack {
        Color(red: 0.11, green: 0.14, blue: 0.32)
            .ignoresSafeArea()
        RealisticSnowballView(
            meltProgress: 0.45,
            isMelting: true,
            worryText: "明天的報告好緊張，怕表現不好"
        )
    }
}
