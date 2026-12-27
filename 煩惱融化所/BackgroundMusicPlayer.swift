import Accelerate
import AVFoundation
import Foundation
import Observation
import SwiftUI

/// 管理 App 柔和且無縫循環的背景音樂播放。
/// 若專案 Bundle 中包含名為 `bgm` 的音訊檔案則優先播放；
/// 否則於記憶體中即時合成一段舒緩的環境鋼琴與暖色合成鋪底（Pad）循環音軌。
@Observable
final class BackgroundMusicPlayer {
    /// 目前背景音樂是否正在播放。
    private(set) var isPlaying = false
    /// 使用者是否已將背景音樂切換為靜音。
    private(set) var isMuted = false

    /// 專責處理音訊硬體與播放器的非同步 Actor，避免阻塞主執行緒介面。
    private let audioEngine = AudioEngine()
    /// 標記播放器是否已完成初始化與音源載入。
    private var hasPreparedPlayer = false
    /// 播放操作世代編號，用於防止快速切換播放／暫停時發生非同步競態條件。
    private var playbackGeneration: UInt64 = 0
    /// 目前進行中的播放準備任務。
    private var playbackTask: Task<Void, Never>?
    /// 監聽音訊工作階段停用通知的非同步任務。
    private var deactivationTask: Task<Void, Never>?
    /// 監聽音訊中斷後建議恢復播放通知的非同步任務。
    private var resumptionTask: Task<Void, Never>?

    /// 播放時淡入的目標音量（範圍 `0.0...1.0`）。
    private let targetVolume: Float = 0.55

    deinit {
        playbackTask?.cancel()
        deactivationTask?.cancel()
        resumptionTask?.cancel()
    }

    /// 視需求啟動背景音樂；若已靜音、正在預覽模式或已播放中則不重複啟動。
    func startIfNeeded() {
        // 在 Xcode SwiftUI Preview 預覽模式下避免自動播放音訊。
        if ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
            return
        }

        guard !isMuted else { return }

        if hasPreparedPlayer {
            if !isPlaying && playbackTask == nil {
                resumeWithFadeIn()
            }
            return
        }

        loadAndStartPlayer(fadeDuration: 2.0)
    }

    /// 切換背景音樂的靜音狀態，並對應執行暫停或淡入恢復播放。
    func toggleMute() {
        isMuted.toggle()

        if isMuted {
            pausePlayback(resetVolume: true)
        } else {
            if hasPreparedPlayer {
                resumeWithFadeIn(duration: 0.8)
            } else {
                loadAndStartPlayer(fadeDuration: 1.2)
            }
        }
    }

    /// 回應 SwiftUI 的 `ScenePhase` 變化：返回前景時恢復播放，退至背景時暫停播放。
    func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .active:
            if !isMuted {
                if hasPreparedPlayer {
                    if !isPlaying && playbackTask == nil {
                        resumeWithFadeIn(duration: 1.0)
                    }
                } else {
                    startIfNeeded()
                }
            }
        case .background:
            pausePlayback(resetVolume: false)
        case .inactive:
            break
        @unknown default:
            break
        }
    }

    /// 註冊系統音訊中斷監聽並載入播放器開始淡入播放。
    private func loadAndStartPlayer(fadeDuration: TimeInterval) {
        guard playbackTask == nil else { return }

        observeAudioInterruptions()
        startPlayback(fadeDuration: fadeDuration)
    }

    /// 在未靜音的情況下，以指定淡入時間恢復播放。
    private func resumeWithFadeIn(duration: TimeInterval = 1.5) {
        guard !isMuted else { return }
        startPlayback(fadeDuration: duration)
    }

    /// 遞增播放世代並啟動背景任務，呼叫 `AudioEngine` 準備與播放音訊。
    private func startPlayback(fadeDuration: TimeInterval) {
        playbackTask?.cancel()
        playbackGeneration &+= 1
        let generation = playbackGeneration
        let engine = audioEngine
        let targetVolume = self.targetVolume

        playbackTask = Task { [weak self] in
            let result = await engine.prepareAndPlay(
                fadeDuration: fadeDuration,
                targetVolume: targetVolume,
                generation: generation
            )
            guard let self else { return }

            if result.prepared {
                self.hasPreparedPlayer = true
            }

            // 若期間已觸發較新的播放／暫停指令，則忽略此舊任務的結果。
            guard generation == self.playbackGeneration else { return }

            if Task.isCancelled || self.isMuted {
                await engine.pause(resetVolume: self.isMuted, generation: generation)
                self.isPlaying = false
            } else {
                self.isPlaying = result.started
            }

            self.playbackTask = nil
        }
    }

    /// 取消進行中的啟動任務、遞增世代編號，並指示 `AudioEngine` 暫停播放。
    private func pausePlayback(resetVolume: Bool) {
        playbackTask?.cancel()
        playbackTask = nil
        isPlaying = false

        playbackGeneration &+= 1
        let generation = playbackGeneration
        let engine = audioEngine

        Task {
            await engine.pause(resetVolume: resetVolume, generation: generation)
        }
    }

    /// 監聽 iOS / visionOS 的音訊工作階段停用與恢復建議通知（例如來電或其他 App 接管音訊）。
    private func observeAudioInterruptions() {
        #if os(iOS) || os(visionOS)
        if deactivationTask == nil {
            deactivationTask = Task { [weak self] in
                let notifications = NotificationCenter.default.notifications(
                    named: AVAudioSession.didBecomeInactiveNotification
                )
                for await _ in notifications {
                    guard let self else { break }
                    self.pausePlayback(resetVolume: false)
                }
            }
        }

        if resumptionTask == nil {
            resumptionTask = Task { [weak self] in
                let notifications = NotificationCenter.default.notifications(
                    named: AVAudioSession.resumptionRecommendationNotification
                )
                for await notification in notifications {
                    guard let self else { break }
                    guard let context = notification.userInfo?[AVAudioSession.resumptionContextKey] as? AVAudioSession.ResumptionContext else {
                        continue
                    }
                    if context.recommendation == .shouldResume && !self.isMuted {
                        self.resumeWithFadeIn(duration: 1.2)
                    }
                }
            }
        }
        #endif
    }

    /// 在主執行緒（MainActor）之外執行 `AVAudioSession` 啟用與 `AVAudioPlayer` 準備／播放，
    /// 避免阻塞式的音訊硬體設定造成畫面卡頓。
    private actor AudioEngine {
        /// 音訊來源型別：內建 Bundle 檔案或程式合成的 WAV 二進位資料。
        private enum AudioSource: Sendable {
            case bundleURL(URL)
            case wavData(Data)
        }

        private var audioPlayer: AVAudioPlayer?
        /// 共用的初始化任務，防止併發呼叫時重複合成音訊。
        private var preparationTask: Task<Void, Never>?
        private var hasConfiguredAudioSession = false
        private var latestGeneration: UInt64 = 0

        /// 確保播放器就緒並以淡入方式開始循環播放，回傳是否已準備完成與是否成功啟動。
        func prepareAndPlay(
            fadeDuration: TimeInterval,
            targetVolume: Float,
            generation: UInt64
        ) async -> (prepared: Bool, started: Bool) {
            guard generation >= latestGeneration else {
                return (audioPlayer != nil, false)
            }
            latestGeneration = generation

            let playerAlreadyExisted = audioPlayer != nil
            let player: AVAudioPlayer?

            if let existingPlayer = audioPlayer {
                player = existingPlayer
            } else {
                player = await preparePlayer()
            }

            guard let player else {
                return (false, false)
            }

            guard generation == latestGeneration, !Task.isCancelled else {
                return (true, false)
            }

            if player.isPlaying {
                return (true, true)
            }

            // 若為既有的播放器恢復播放，重新啟用音訊工作階段以應對中斷或背景切換。
            if playerAlreadyExisted {
                await configureAndActivateAudioSession()
                guard generation == latestGeneration, !Task.isCancelled else {
                    return (true, false)
                }
            }

            player.volume = 0
            let started = player.play()
            if started {
                player.setVolume(targetVolume, fadeDuration: fadeDuration)
            }
            return (true, started)
        }

        /// 暫停音訊播放；若指定 `resetVolume` 則同時將音量歸零。
        func pause(resetVolume: Bool, generation: UInt64) {
            guard generation >= latestGeneration else { return }
            latestGeneration = generation

            audioPlayer?.pause()
            if resetVolume {
                audioPlayer?.volume = 0
            }
        }

        /// 延遲建立並預載無限循環的 `AVAudioPlayer`，若已有進行中的準備任務則直接等待其結果。
        private func preparePlayer() async -> AVAudioPlayer? {
            if let audioPlayer {
                return audioPlayer
            }

            if let preparationTask {
                await preparationTask.value
                return audioPlayer
            }

            let task = Task {
                let audioSource = await Self.prepareAudioSource()
                await self.configureAndActivateAudioSession()

                do {
                    let player: AVAudioPlayer
                    switch audioSource {
                    case .bundleURL(let url):
                        player = try AVAudioPlayer(contentsOf: url)
                    case .wavData(let data):
                        player = try AVAudioPlayer(data: data, fileTypeHint: AVFileType.wav.rawValue)
                    }

                    // 設為 -1 代表無限循環播放。
                    player.numberOfLoops = -1
                    player.volume = 0
                    player.prepareToPlay()
                    self.audioPlayer = player
                } catch {
                    self.audioPlayer = nil
                }
            }

            preparationTask = task
            await task.value
            preparationTask = nil
            return audioPlayer
        }

        /// 設定並啟用音訊工作階段，使用 `.playback` 搭配 `.mixWithOthers` 以友善共存於其他音訊。
        private func configureAndActivateAudioSession() async {
            #if os(iOS) || os(visionOS)
            let session = AVAudioSession.sharedInstance()
            do {
                if !hasConfiguredAudioSession {
                    try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
                    hasConfiguredAudioSession = true
                }
                _ = try await session.activate()
            } catch {
                // 即使設定失敗仍會嘗試以預設音訊工作階段進行播放。
            }
            #endif
        }

        /// 優先尋找專案內的 `bgm` 音訊檔案；若未找到，則在背景執行緒即時合成環境音樂 WAV 資料。
        private nonisolated static func prepareAudioSource() async -> AudioSource {
            let supportedExtensions = ["m4a", "mp3", "wav", "aac"]
            for ext in supportedExtensions {
                if let url = Bundle.main.url(forResource: "bgm", withExtension: ext) {
                    return .bundleURL(url)
                }
            }

            let wavData = await Task.detached(priority: .userInitiated) {
                AmbientMusicSynthesizer.makeSoothingLoopWAVData()
            }.value

            return .wavData(wavData)
        }
    }
}

/// 以程式即時合成一段 32 秒無縫循環的立體聲環境療癒音樂
/// （包含溫暖鋪底和弦、柔和低音、以及帶有擴散殘響的毛氈鋼琴／鋼片琴旋律），
/// 並運用 Accelerate（`vDSP` / `vForce`）向量化運算，即使在 Debug 建置下也能極速產生。
fileprivate nonisolated enum AmbientMusicSynthesizer {
    /// 單一小節的和弦結構定義。
    private struct ChordBar {
        /// 小節起始時間（秒）。
        let startSeconds: Double
        /// 低音根音的 MIDI 音高編號。
        let bassMIDI: Int
        /// 和弦鋪底（Pad）各聲部的 MIDI 音高編號陣列。
        let padMIDI: [Int]
    }

    /// 單一旋律音符的演奏參數定義。
    private struct MelodyNote {
        /// 音符起始時間（秒）。
        let startSeconds: Double
        /// MIDI 音高編號。
        let midi: Int
        /// 觸鍵力度（`0.0...1.0`）。
        let velocity: Float
        /// 衰減時間常數（秒）。
        let decaySeconds: Double
        /// 立體聲聲像位置（`-1.0` 偏左至 `1.0` 偏右）。
        let pan: Float
    }

    /// 合成取樣率（Hz）。
    private static let sampleRate = 32_000
    /// 循環音軌總長度（秒）。
    private static let totalSeconds = 32.0
    /// 循環音軌總取樣點數。
    private static let totalSamples = Int(Double(sampleRate) * totalSeconds)

    /// 合成完整的 32 秒立體聲環境音樂並編碼為 16-bit PCM WAV 格式資料。
    static func makeSoothingLoopWAVData() -> Data {
        var padLeft = [Float](repeating: 0, count: totalSamples)
        var padRight = [Float](repeating: 0, count: totalSamples)
        var keysLeft = [Float](repeating: 0, count: totalSamples)
        var keysRight = [Float](repeating: 0, count: totalSamples)

        // F 大調 8 小節和弦進行（每小節 4 秒，60 BPM）
        // Fmaj9 -> Fmaj9 -> Dm9 -> Dm9 -> Bbmaj7 -> Am7 -> Gm9 -> C6/9
        let chords: [ChordBar] = [
            ChordBar(startSeconds: 0, bassMIDI: 41, padMIDI: [48, 53, 55, 57, 64]),
            ChordBar(startSeconds: 4, bassMIDI: 41, padMIDI: [48, 52, 55, 57, 60]),
            ChordBar(startSeconds: 8, bassMIDI: 38, padMIDI: [45, 50, 52, 53, 60]),
            ChordBar(startSeconds: 12, bassMIDI: 38, padMIDI: [45, 48, 52, 53, 57]),
            ChordBar(startSeconds: 16, bassMIDI: 46, padMIDI: [46, 53, 57, 60, 62]),
            ChordBar(startSeconds: 20, bassMIDI: 45, padMIDI: [45, 52, 55, 60]),
            ChordBar(startSeconds: 24, bassMIDI: 43, padMIDI: [43, 50, 53, 57, 60]),
            ChordBar(startSeconds: 28, bassMIDI: 48, padMIDI: [43, 48, 50, 55, 57])
        ]

        // 稀疏且平靜的毛氈鋼琴／鋼片琴主旋律與柔和內聲部分解和弦
        let notes: [MelodyNote] = [
            // 第 0 小節 (Fmaj9)
            MelodyNote(startSeconds: 0.0, midi: 60, velocity: 0.42, decaySeconds: 3.4, pan: -0.25),
            MelodyNote(startSeconds: 1.0, midi: 67, velocity: 0.50, decaySeconds: 3.2, pan: 0.15),
            MelodyNote(startSeconds: 2.0, midi: 69, velocity: 0.66, decaySeconds: 3.8, pan: 0.25),
            MelodyNote(startSeconds: 3.0, midi: 67, velocity: 0.40, decaySeconds: 3.0, pan: -0.10),
            // 第 1 小節 (Fmaj9)
            MelodyNote(startSeconds: 4.0, midi: 64, velocity: 0.56, decaySeconds: 3.6, pan: -0.20),
            MelodyNote(startSeconds: 5.5, midi: 65, velocity: 0.45, decaySeconds: 3.0, pan: 0.10),
            MelodyNote(startSeconds: 6.5, midi: 67, velocity: 0.58, decaySeconds: 3.4, pan: 0.20),
            MelodyNote(startSeconds: 7.5, midi: 60, velocity: 0.28, decaySeconds: 2.8, pan: -0.30),
            // 第 2 小節 (Dm9)
            MelodyNote(startSeconds: 8.0, midi: 69, velocity: 0.66, decaySeconds: 3.8, pan: -0.15),
            MelodyNote(startSeconds: 9.0, midi: 64, velocity: 0.36, decaySeconds: 3.0, pan: 0.25),
            MelodyNote(startSeconds: 10.0, midi: 65, velocity: 0.56, decaySeconds: 3.4, pan: -0.10),
            MelodyNote(startSeconds: 11.0, midi: 72, velocity: 0.50, decaySeconds: 3.8, pan: 0.30),
            // 第 3 小節 (Dm9)
            MelodyNote(startSeconds: 12.0, midi: 69, velocity: 0.54, decaySeconds: 3.6, pan: -0.20),
            MelodyNote(startSeconds: 13.0, midi: 60, velocity: 0.30, decaySeconds: 3.0, pan: 0.25),
            MelodyNote(startSeconds: 14.0, midi: 67, velocity: 0.50, decaySeconds: 3.4, pan: 0.15),
            MelodyNote(startSeconds: 15.0, midi: 65, velocity: 0.42, decaySeconds: 3.2, pan: -0.15),
            // 第 4 小節 (Bbmaj7)
            MelodyNote(startSeconds: 16.0, midi: 62, velocity: 0.46, decaySeconds: 3.4, pan: -0.25),
            MelodyNote(startSeconds: 17.0, midi: 69, velocity: 0.60, decaySeconds: 3.6, pan: 0.20),
            MelodyNote(startSeconds: 18.0, midi: 72, velocity: 0.62, decaySeconds: 4.0, pan: 0.10),
            MelodyNote(startSeconds: 19.0, midi: 69, velocity: 0.44, decaySeconds: 3.2, pan: -0.20),
            // 第 5 小節 (Am7)
            MelodyNote(startSeconds: 20.0, midi: 67, velocity: 0.60, decaySeconds: 3.6, pan: 0.15),
            MelodyNote(startSeconds: 21.5, midi: 64, velocity: 0.42, decaySeconds: 3.2, pan: -0.20),
            MelodyNote(startSeconds: 22.5, midi: 72, velocity: 0.52, decaySeconds: 3.8, pan: 0.25),
            MelodyNote(startSeconds: 23.5, midi: 64, velocity: 0.28, decaySeconds: 2.8, pan: -0.25),
            // 第 6 小節 (Gm9)
            MelodyNote(startSeconds: 24.0, midi: 69, velocity: 0.60, decaySeconds: 3.6, pan: -0.15),
            MelodyNote(startSeconds: 25.0, midi: 65, velocity: 0.40, decaySeconds: 3.0, pan: 0.20),
            MelodyNote(startSeconds: 26.0, midi: 67, velocity: 0.54, decaySeconds: 3.4, pan: -0.25),
            MelodyNote(startSeconds: 27.0, midi: 65, velocity: 0.40, decaySeconds: 3.2, pan: 0.15),
            // 第 7 小節 (C6/9)
            MelodyNote(startSeconds: 28.0, midi: 64, velocity: 0.56, decaySeconds: 3.6, pan: -0.10),
            MelodyNote(startSeconds: 29.5, midi: 62, velocity: 0.46, decaySeconds: 3.4, pan: 0.20),
            MelodyNote(startSeconds: 30.5, midi: 67, velocity: 0.44, decaySeconds: 3.6, pan: -0.20)
        ]

        // 每個和弦持續 5.8 秒，讓相鄰小節之間有柔和的交疊淡入淡出。
        let barDuration = 5.8
        let barCount = Int(barDuration * Double(sampleRate))
        let bassEnvelope = makeCosineEnvelope(
            count: barCount,
            attackCount: Int(1.2 * Double(sampleRate)),
            releaseCount: Int(1.6 * Double(sampleRate))
        )
        let padEnvelope = makeCosineEnvelope(
            count: barCount,
            attackCount: Int(1.4 * Double(sampleRate)),
            releaseCount: Int(1.6 * Double(sampleRate))
        )

        // 可重複使用的暫存緩衝區，避免合成過程中反覆配置記憶體。
        var scratchA = [Float](repeating: 0, count: Int(14.0 * Double(sampleRate)))
        var scratchB = [Float](repeating: 0, count: Int(14.0 * Double(sampleRate)))
        var scratchC = [Float](repeating: 0, count: Int(14.0 * Double(sampleRate)))
        var phaseDouble = [Double](repeating: 0, count: Int(14.0 * Double(sampleRate)))

        // 1. 合成溫暖的和弦鋪底與柔和低音
        for chord in chords {
            // 提前 0.6 秒開始淡入，使和弦轉換更滑順且首尾自然銜接。
            let startIndex = Int((chord.startSeconds - 0.6) * Double(sampleRate))

            renderWarmBass(
                midi: chord.bassMIDI,
                startIndex: startIndex,
                count: barCount,
                amplitude: 0.13,
                envelope: bassEnvelope,
                scratchA: &scratchA,
                scratchB: &scratchB,
                phaseDouble: &phaseDouble,
                left: &padLeft,
                right: &padRight
            )

            // 依和弦音數進行均方根音量補償，並將各音分散於左右聲場。
            let noteAmp: Float = 0.085 / Float(chord.padMIDI.count).squareRoot()
            for (index, midi) in chord.padMIDI.enumerated() {
                let pan = Float(index) / Float(max(chord.padMIDI.count - 1, 1)) * 0.6 - 0.3
                renderPadVoice(
                    midi: midi,
                    startIndex: startIndex,
                    count: barCount,
                    amplitude: noteAmp,
                    pan: pan,
                    envelope: padEnvelope,
                    scratchA: &scratchA,
                    scratchB: &scratchB,
                    scratchC: &scratchC,
                    phaseDouble: &phaseDouble,
                    left: &padLeft,
                    right: &padRight
                )
            }
        }

        // 在 32 秒的鋪底音軌上套用緩慢且無縫的 4 週期低頻呼吸調變（LFO）
        var lfo = [Float](repeating: 0, count: totalSamples)
        var lfoInitial: Float = 0
        var lfoStep = Float(2.0 * Double.pi * 4.0 / Double(totalSamples))
        vDSP_vramp(&lfoInitial, &lfoStep, &lfo, 1, vDSP_Length(totalSamples))
        var lfoLen = Int32(totalSamples)
        vvsinf(&lfo, lfo, &lfoLen)
        var lfoDepth: Float = 0.12
        var lfoOffset: Float = 0.88
        vDSP_vsmsa(lfo, 1, &lfoDepth, &lfoOffset, &lfo, 1, vDSP_Length(totalSamples))
        vDSP_vmul(padLeft, 1, lfo, 1, &padLeft, 1, vDSP_Length(totalSamples))
        vDSP_vmul(padRight, 1, lfo, 1, &padRight, 1, vDSP_Length(totalSamples))

        // 2. 合成毛氈鋼琴／鋼片琴旋律層
        for note in notes {
            renderFeltKeyNote(
                note,
                scratchA: &scratchA,
                scratchB: &scratchB,
                scratchC: &scratchC,
                phaseDouble: &phaseDouble,
                left: &keysLeft,
                right: &keysRight
            )
        }

        // 3. 混合鋪底與旋律的乾聲（Dry）音軌
        var mixLeft = [Float](repeating: 0, count: totalSamples)
        var mixRight = [Float](repeating: 0, count: totalSamples)
        vDSP_vadd(padLeft, 1, keysLeft, 1, &mixLeft, 1, vDSP_Length(totalSamples))
        vDSP_vadd(padRight, 1, keysRight, 1, &mixRight, 1, vDSP_Length(totalSamples))

        // 4. 套用無縫循環立體聲殘響，並加上溫暖的低通高頻阻尼
        var wetLeft = [Float](repeating: 0, count: totalSamples)
        var wetRight = [Float](repeating: 0, count: totalSamples)
        applyCircularStereoReverb(
            dryLeft: mixLeft,
            dryRight: mixRight,
            wetLeft: &wetLeft,
            wetRight: &wetRight
        )

        // 5. 依比例混合乾聲（Dry）與殘響濕聲（Wet）
        var dryGain: Float = 0.72
        var wetGain: Float = 0.42
        vDSP_vsmul(mixLeft, 1, &dryGain, &mixLeft, 1, vDSP_Length(totalSamples))
        vDSP_vsmul(mixRight, 1, &dryGain, &mixRight, 1, vDSP_Length(totalSamples))
        vDSP_vsma(wetLeft, 1, &wetGain, mixLeft, 1, &mixLeft, 1, vDSP_Length(totalSamples))
        vDSP_vsma(wetRight, 1, &wetGain, mixRight, 1, &mixRight, 1, vDSP_Length(totalSamples))

        // 6. 進行峰值正規化並套用柔和的雙曲正切（tanh）暖色軟飽和處理，避免削波失真
        var peakL: Float = 0
        var peakR: Float = 0
        vDSP_maxmgv(mixLeft, 1, &peakL, vDSP_Length(totalSamples))
        vDSP_maxmgv(mixRight, 1, &peakR, vDSP_Length(totalSamples))
        let maxPeak = max(0.0001, max(peakL, peakR))

        let softScale: Float = 1.15
        var preGain = (0.78 / maxPeak) * softScale
        var postGain = 1.0 / tanh(softScale)
        var sampleCount32 = Int32(totalSamples)

        vDSP_vsmul(mixLeft, 1, &preGain, &mixLeft, 1, vDSP_Length(totalSamples))
        vDSP_vsmul(mixRight, 1, &preGain, &mixRight, 1, vDSP_Length(totalSamples))
        vvtanhf(&mixLeft, mixLeft, &sampleCount32)
        vvtanhf(&mixRight, mixRight, &sampleCount32)
        vDSP_vsmul(mixLeft, 1, &postGain, &mixLeft, 1, vDSP_Length(totalSamples))
        vDSP_vsmul(mixRight, 1, &postGain, &mixRight, 1, vDSP_Length(totalSamples))

        return encodeStereoWAV(left: mixLeft, right: mixRight, sampleRate: sampleRate)
    }

    /// 將 MIDI 音高編號轉換為對應的頻率（Hz，以 A4 = 440 Hz 為基準）。
    private static func midiToFrequency(_ midi: Int) -> Double {
        440.0 * pow(2.0, Double(midi - 69) / 12.0)
    }

    /// 以 `Double` 精度累加相位並產生指定頻率的正弦波，再轉存至 `Float` 緩衝區以減少相位漂移誤差。
    private static func fillSine(
        frequency: Double,
        count: Int,
        phaseDouble: inout [Double],
        into output: inout [Float]
    ) {
        var initial = 0.0
        var step = 2.0 * Double.pi * frequency / Double(sampleRate)
        vDSP_vrampD(&initial, &step, &phaseDouble, 1, vDSP_Length(count))
        var len = Int32(count)
        vvsin(&phaseDouble, phaseDouble, &len)
        vDSP_vdpsp(phaseDouble, 1, &output, 1, vDSP_Length(count))
    }

    /// 建立平滑的餘弦起音（Attack）與釋音（Release）包絡線，消除波形起迄點的爆音（Click）。
    private static func makeCosineEnvelope(count: Int, attackCount: Int, releaseCount: Int) -> [Float] {
        var env = [Float](repeating: 1.0, count: count)
        let safeAttack = min(attackCount, count)
        let safeRelease = min(releaseCount, count - safeAttack)
        let releaseStart = count - safeRelease

        if safeAttack > 0 {
            var start: Float = 0
            var step = Float(Double.pi / Double(safeAttack))
            env.withUnsafeMutableBufferPointer { buf in
                guard let base = buf.baseAddress else { return }
                vDSP_vramp(&start, &step, base, 1, vDSP_Length(safeAttack))
                var len = Int32(safeAttack)
                vvcosf(base, base, &len)
                var scale: Float = -0.5
                var offset: Float = 0.5
                vDSP_vsmsa(base, 1, &scale, &offset, base, 1, vDSP_Length(safeAttack))
            }
        }

        if safeRelease > 0 {
            var start: Float = 0
            var step = Float(Double.pi / Double(safeRelease))
            env.withUnsafeMutableBufferPointer { buf in
                guard let base = buf.baseAddress else { return }
                let relPtr = base.advanced(by: releaseStart)
                vDSP_vramp(&start, &step, relPtr, 1, vDSP_Length(safeRelease))
                var len = Int32(safeRelease)
                vvcosf(relPtr, relPtr, &len)
                var scale: Float = 0.5
                var offset: Float = 0.5
                vDSP_vsmsa(relPtr, 1, &scale, &offset, relPtr, 1, vDSP_Length(safeRelease))
            }
        }

        return env
    }

    /// 將來源音訊乘以增益後，以循環繞回（Wrap-around）方式疊加至目標音軌，確保 32 秒首尾無縫銜接。
    private static func addWrapped(
        source: [Float],
        count: Int,
        gain: Float,
        startIndex: Int,
        into destination: inout [Float]
    ) {
        var g = gain
        let wrappedStart = wrappedIndex(startIndex)
        let firstChunk = min(count, totalSamples - wrappedStart)
        let secondChunk = count - firstChunk

        source.withUnsafeBufferPointer { srcBuf in
            destination.withUnsafeMutableBufferPointer { dstBuf in
                guard let src = srcBuf.baseAddress, let dst = dstBuf.baseAddress else { return }
                if firstChunk > 0 {
                    let dstPtr = dst.advanced(by: wrappedStart)
                    vDSP_vsma(src, 1, &g, dstPtr, 1, dstPtr, 1, vDSP_Length(firstChunk))
                }
                if secondChunk > 0 {
                    let srcPtr = src.advanced(by: firstChunk)
                    vDSP_vsma(srcPtr, 1, &g, dst, 1, dst, 1, vDSP_Length(secondChunk))
                }
            }
        }
    }

    /// 合成溫暖低音聲部（基頻搭配適度二次泛音），並置中寫入左右聲道。
    private static func renderWarmBass(
        midi: Int,
        startIndex: Int,
        count: Int,
        amplitude: Float,
        envelope: [Float],
        scratchA: inout [Float],
        scratchB: inout [Float],
        phaseDouble: inout [Double],
        left: inout [Float],
        right: inout [Float]
    ) {
        let freq = midiToFrequency(midi)
        fillSine(frequency: freq, count: count, phaseDouble: &phaseDouble, into: &scratchA)
        fillSine(frequency: freq * 2.0, count: count, phaseDouble: &phaseDouble, into: &scratchB)

        // 加入柔和的二次泛音，讓低音在手機小型揚聲器上也能保持溫暖且清晰可聞。
        var h2Gain: Float = 0.25
        vDSP_vsma(scratchB, 1, &h2Gain, scratchA, 1, &scratchA, 1, vDSP_Length(count))
        vDSP_vmul(scratchA, 1, envelope, 1, &scratchA, 1, vDSP_Length(count))

        addWrapped(source: scratchA, count: count, gain: amplitude, startIndex: startIndex, into: &left)
        addWrapped(source: scratchA, count: count, gain: amplitude, startIndex: startIndex, into: &right)
    }

    /// 合成寬廣的立體聲鋪底（Pad）聲部：左右聲道以 ±0.16 Hz 微幅失諧（Detune）營造空間流動感。
    private static func renderPadVoice(
        midi: Int,
        startIndex: Int,
        count: Int,
        amplitude: Float,
        pan: Float,
        envelope: [Float],
        scratchA: inout [Float],
        scratchB: inout [Float],
        scratchC: inout [Float],
        phaseDouble: inout [Double],
        left: inout [Float],
        right: inout [Float]
    ) {
        let baseFreq = midiToFrequency(midi)
        fillSine(frequency: baseFreq - 0.16, count: count, phaseDouble: &phaseDouble, into: &scratchA)
        fillSine(frequency: baseFreq + 0.16, count: count, phaseDouble: &phaseDouble, into: &scratchB)
        fillSine(frequency: baseFreq * 2.0, count: count, phaseDouble: &phaseDouble, into: &scratchC)

        var overtoneGain: Float = 0.09
        vDSP_vsma(scratchC, 1, &overtoneGain, scratchA, 1, &scratchA, 1, vDSP_Length(count))
        vDSP_vsma(scratchC, 1, &overtoneGain, scratchB, 1, &scratchB, 1, vDSP_Length(count))

        vDSP_vmul(scratchA, 1, envelope, 1, &scratchA, 1, vDSP_Length(count))
        vDSP_vmul(scratchB, 1, envelope, 1, &scratchB, 1, vDSP_Length(count))

        let gainL = amplitude * (0.55 - 0.30 * pan)
        let gainR = amplitude * (0.55 + 0.30 * pan)
        addWrapped(source: scratchA, count: count, gain: gainL, startIndex: startIndex, into: &left)
        addWrapped(source: scratchB, count: count, gain: gainR, startIndex: startIndex, into: &right)
    }

    /// 合成單顆毛氈鋼琴／鋼片琴音符：疊加三層不同衰減速度的泛音並套用立體聲聲像。
    private static func renderFeltKeyNote(
        _ note: MelodyNote,
        scratchA: inout [Float],
        scratchB: inout [Float],
        scratchC: inout [Float],
        phaseDouble: inout [Double],
        left: inout [Float],
        right: inout [Float]
    ) {
        let freq = midiToFrequency(note.midi)
        let startIndex = Int(note.startSeconds * Double(sampleRate))
        let durationSeconds = min(note.decaySeconds * 4.5, 14.0)
        let count = Int(durationSeconds * Double(sampleRate))
        let attackCount = Int(0.028 * Double(sampleRate))
        let tailFadeCount = Int(0.25 * Double(sampleRate))
        let shape = makeCosineEnvelope(count: count, attackCount: attackCount, releaseCount: tailFadeCount)

        // 基頻搭配指數衰減包絡
        fillSine(frequency: freq, count: count, phaseDouble: &phaseDouble, into: &scratchA)
        fillExponentialDecay(tauSeconds: note.decaySeconds, count: count, into: &scratchC)
        vDSP_vmul(scratchA, 1, scratchC, 1, &scratchA, 1, vDSP_Length(count))

        // 二次泛音（音色較溫潤，衰減速度較快）
        fillSine(frequency: freq * 2.0, count: count, phaseDouble: &phaseDouble, into: &scratchB)
        fillExponentialDecay(tauSeconds: note.decaySeconds * 0.45, count: count, into: &scratchC)
        vDSP_vmul(scratchB, 1, scratchC, 1, &scratchB, 1, vDSP_Length(count))
        var h2Amp: Float = 0.18
        vDSP_vsma(scratchB, 1, &h2Amp, scratchA, 1, &scratchA, 1, vDSP_Length(count))

        // 三次泛音（起音瞬間帶出細緻清脆的晶亮感）
        fillSine(frequency: freq * 3.0, count: count, phaseDouble: &phaseDouble, into: &scratchB)
        fillExponentialDecay(tauSeconds: note.decaySeconds * 0.20, count: count, into: &scratchC)
        vDSP_vmul(scratchB, 1, scratchC, 1, &scratchB, 1, vDSP_Length(count))
        var h3Amp: Float = 0.035
        vDSP_vsma(scratchB, 1, &h3Amp, scratchA, 1, &scratchA, 1, vDSP_Length(count))

        // 套用無爆音的起音與尾韻淡出包絡
        vDSP_vmul(scratchA, 1, shape, 1, &scratchA, 1, vDSP_Length(count))

        let baseAmp = 0.19 * note.velocity
        let gainL = baseAmp * (0.55 - 0.35 * note.pan)
        let gainR = baseAmp * (0.55 + 0.35 * note.pan)
        addWrapped(source: scratchA, count: count, gain: gainL, startIndex: startIndex, into: &left)
        addWrapped(source: scratchA, count: count, gain: gainR, startIndex: startIndex, into: &right)
    }

    /// 產生指數衰減曲線 `e^(-t / tau)`，用於模擬琴弦自然餘韻衰減。
    private static func fillExponentialDecay(tauSeconds: Double, count: Int, into output: inout [Float]) {
        var initial: Float = 0
        var step = Float(-1.0 / (tauSeconds * Double(sampleRate)))
        vDSP_vramp(&initial, &step, &output, 1, vDSP_Length(count))
        var len = Int32(count)
        vvexpf(&output, output, &len)
    }

    /// 透過多抽頭（Multi-tap）立體聲延遲反射與循環低通濾波，產生首尾無縫銜接的空間殘響。
    private static func applyCircularStereoReverb(
        dryLeft: [Float],
        dryRight: [Float],
        wetLeft: inout [Float],
        wetRight: inout [Float]
    ) {
        // 多抽頭立體聲擴散反射參數（延遲毫秒數、增益、是否左右聲道交叉反射）
        let taps: [(delayMs: Int, gain: Float, cross: Bool)] = [
            (53, 0.34, false),
            (89, 0.28, true),
            (137, 0.24, false),
            (211, 0.20, true),
            (313, 0.16, false),
            (439, 0.13, true),
            (617, 0.10, false),
            (823, 0.08, true)
        ]

        for tap in taps {
            let delaySamples = tap.delayMs * sampleRate / 1000
            if tap.cross {
                addWrapped(source: dryRight, count: totalSamples, gain: tap.gain, startIndex: delaySamples, into: &wetLeft)
                addWrapped(source: dryLeft, count: totalSamples, gain: tap.gain, startIndex: delaySamples, into: &wetRight)
            } else {
                addWrapped(source: dryLeft, count: totalSamples, gain: tap.gain, startIndex: delaySamples, into: &wetLeft)
                addWrapped(source: dryRight, count: totalSamples, gain: tap.gain, startIndex: delaySamples, into: &wetRight)
            }
        }

        // 對殘響濕聲套用溫潤的一階低通濾波器，並預先跨循環邊界暖機以避免接縫突變
        applyCircularLowPass(&wetLeft, alpha: 0.20)
        applyCircularLowPass(&wetRight, alpha: 0.20)
    }

    /// 套用一階循環低通濾波器（One-pole IIR）：先取尾端取樣暖機再濾波，確保循環邊界連續不跳動。
    private static func applyCircularLowPass(_ signal: inout [Float], alpha: Float) {
        let warmup = min(4096, totalSamples)
        let paddedCount = warmup + totalSamples
        var input = [Float](repeating: 0, count: paddedCount + 2)
        var output = [Float](repeating: 0, count: paddedCount + 2)

        signal.withUnsafeBufferPointer { sigBuf in
            input.withUnsafeMutableBufferPointer { inBuf in
                guard let src = sigBuf.baseAddress, let dst = inBuf.baseAddress else { return }
                dst.advanced(by: 2).update(from: src.advanced(by: totalSamples - warmup), count: warmup)
                dst.advanced(by: 2 + warmup).update(from: src, count: totalSamples)
            }
        }

        // 一階 IIR 濾波方程式：y[n] = alpha * x[n] + (1 - alpha) * y[n - 1]
        var coeffs: [Float] = [alpha, 0, 0, -(1 - alpha), 0]
        vDSP_deq22(input, 1, &coeffs, &output, 1, vDSP_Length(paddedCount))

        output.withUnsafeBufferPointer { outBuf in
            signal.withUnsafeMutableBufferPointer { sigBuf in
                guard let src = outBuf.baseAddress, let dst = sigBuf.baseAddress else { return }
                dst.update(from: src.advanced(by: 2 + warmup), count: totalSamples)
            }
        }
    }

    /// 將任意整數索引正規化至 `[0, totalSamples)` 循環範圍內。
    private static func wrappedIndex(_ index: Int) -> Int {
        var idx = index % totalSamples
        if idx < 0 {
            idx += totalSamples
        }
        return idx
    }

    /// 將浮點數左右聲道音訊打包為標準 44 位元組標頭的 16-bit 立體聲交錯 PCM WAV 二進位資料。
    private static func encodeStereoWAV(left: [Float], right: [Float], sampleRate: Int) -> Data {
        let numChannels: UInt16 = 2
        let bitsPerSample: UInt16 = 16
        let byteRate = UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign = numChannels * (bitsPerSample / 8)
        let dataByteCount = UInt32(left.count) * UInt32(blockAlign)
        let riffChunkSize = 36 + dataByteCount

        var data = Data(capacity: Int(44 + dataByteCount))

        func appendASCII(_ string: String) {
            data.append(contentsOf: string.utf8)
        }

        func appendUInt32(_ value: UInt32) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        func appendUInt16(_ value: UInt16) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        // 寫入標準 RIFF / WAVE 檔案標頭與 fmt / data 子區塊資訊
        appendASCII("RIFF")
        appendUInt32(riffChunkSize)
        appendASCII("WAVE")
        appendASCII("fmt ")
        appendUInt32(16) // PCM 子區塊長度
        appendUInt16(1)  // 線性 PCM 格式代碼
        appendUInt16(numChannels)
        appendUInt32(UInt32(sampleRate))
        appendUInt32(byteRate)
        appendUInt16(blockAlign)
        appendUInt16(bitsPerSample)
        appendASCII("data")
        appendUInt32(dataByteCount)

        // 透過 vDSP 將波形裁切至 [-1, 1]、縮放為 Int16 範圍並交錯寫入立體聲 PCM 緩衝區
        var minVal: Float = -1.0
        var maxVal: Float = 1.0
        var scale: Float = 32767.0
        var scaledL = [Float](repeating: 0, count: left.count)
        var scaledR = [Float](repeating: 0, count: right.count)

        vDSP_vclip(left, 1, &minVal, &maxVal, &scaledL, 1, vDSP_Length(left.count))
        vDSP_vclip(right, 1, &minVal, &maxVal, &scaledR, 1, vDSP_Length(right.count))
        vDSP_vsmul(scaledL, 1, &scale, &scaledL, 1, vDSP_Length(left.count))
        vDSP_vsmul(scaledR, 1, &scale, &scaledR, 1, vDSP_Length(right.count))

        let headerCount = data.count
        data.count = headerCount + Int(dataByteCount)
        data.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            let pcm = baseAddress
                .advanced(by: headerCount)
                .assumingMemoryBound(to: Int16.self)

            vDSP_vfix16(scaledL, 1, pcm, 2, vDSP_Length(left.count))
            vDSP_vfix16(scaledR, 1, pcm.advanced(by: 1), 2, vDSP_Length(right.count))
        }

        return data
    }
}
