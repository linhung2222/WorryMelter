<a id="english"></a>

<div align="center">

# ❄️ Worry Melter · 煩惱融化所

### *Seal your worries into a snowball, watch them gently melt away, and leave with a lighter heart.* ✨

<p>
  <img src="https://img.shields.io/badge/Swift-5-F05138?style=for-the-badge&logo=swift&logoColor=white" alt="Swift 5" />
  <img src="https://img.shields.io/badge/SwiftUI-Canvas%20%26%20MeshGradient-007AFF?style=for-the-badge&logo=apple&logoColor=white" alt="SwiftUI" />
  <img src="https://img.shields.io/badge/Platforms-iOS%20%7C%20iPadOS%20%7C%20macOS%20%7C%20visionOS-3B3478?style=for-the-badge&logo=apple&logoColor=white" alt="Platforms" />
  <img src="https://img.shields.io/badge/Audio-Accelerate%20DSP-1DA1F2?style=for-the-badge&logo=applemusic&logoColor=white" alt="Accelerate DSP Audio" />
  <img src="https://img.shields.io/badge/Dependencies-Zero-20B2AA?style=for-the-badge" alt="Zero Dependencies" />
</p>

<p>
  <strong>🌐 English</strong> &nbsp;|&nbsp; <a href="#chinese"><strong>繁體中文</strong></a>
</p>

<p>
  <a href="#en-screenshots">📸 Screenshots</a> &nbsp;·&nbsp;
  <a href="#en-features">✨ Features</a> &nbsp;·&nbsp;
  <a href="#en-under-the-hood">🎨 Under the Hood</a> &nbsp;·&nbsp;
  <a href="#en-structure">🗂️ Structure</a> &nbsp;·&nbsp;
  <a href="#en-getting-started">🚀 Getting Started</a>
</p>

</div>

---

## 🌙 About

**Worry Melter (煩惱融化所)** is a serene, mindful healing app crafted purely with **SwiftUI**, **AVFoundation**, and **Accelerate** — with **zero third-party dependencies** and **zero static texture assets**.

Whenever your mind feels heavy, write down what is troubling you and seal it inside a hand-sculpted snowball. For the next 60 seconds, breathe alongside a drifting aurora night sky, quiet snowfall, and soothing synthesized piano ambience as your worry visibly softens, drips into a shimmering puddle, and dissolves into mist — leaving behind a warm, comforting message.

---

<a id="en-screenshots"></a>

## 📸 Screenshots

| 1. Quiet Arrival | 2. Write Your Worry | 3. Sealed & Melting | 4. Dissolving Away | 5. Lightened Heart |
| :---: | :---: | :---: | :---: | :---: |
| <img src="screenshots/01-home.png" width="180" alt="Home Screen" /> | <img src="screenshots/02-input.png" width="180" alt="Write Your Worry" /> | <img src="screenshots/03-melting-start.png" width="180" alt="Snowball Melting Start" /> | <img src="screenshots/04-melting-progress.png" width="180" alt="Snowball Melting Progress" /> | <img src="screenshots/05-healed.png" width="180" alt="Comforting Message" /> |
| *A pristine snowball awaits under a calm night sky* | *Write down what's on your mind and tap to seal it* | *Your worry appears inside as the first droplets fall* | *The snowball shrinks into a rippling puddle and mist* | *Receive a warm quote and let go of another worry* |

---

<a id="en-features"></a>

## ✨ Features

| Category | Highlights |
| :--- | :--- |
| 🧘 **3-Step Mindful Ritual** | **Write & Seal → 60s Melting Countdown → Comforting Quote** — a distraction-free emotional release flow with monospaced countdown digits and smooth transitions. |
| ❄️ **Procedural Realistic Snowball** | Hand-crafted entirely in SwiftUI `Canvas` with 3D spherical lighting, velvety snow grains, twinkling ice crystals, gravity-driven melting deformation, dripping water beads, expanding puddle reflections, concentric ripples, and rising mist. |
| 🌌 **Living Aurora Night Sky** | A 3×3 `MeshGradient` with organically drifting control points that smoothly cycles across 4 curated night palettes (*Indigo Night*, *Violet Mist*, *Deep Sea Aurora*, *Warm Dusk Violet*) in perceptual color space. |
| 🌨️ **Deterministic Parallax Snowfall** | 38 depth-layered snowflakes generated via a seeded `SplitMix64` PRNG with natural wind drift, sinusoidal sway, radial bokeh glow, and gentle twinkling. |
| 🎵 **Built-In Procedural Ambient BGM** | Synthesizes a seamless **32-second stereo 16-bit PCM WAV loop** in F Major (60 BPM) on the fly using **Accelerate (`vDSP` / `vForce`)** — featuring warm bass, breathing LFO pad chords, felt-piano/celesta notes, circular stereo reverb, and `tanh` soft saturation. Also supports dropping in a custom `bgm` audio file (`.m4a`, `.mp3`, `.wav`, `.aac`). |
| ♿ **Accessibility First** | Respects `accessibilityReduceMotion` across background, snowfall, and snowball animations, provides VoiceOver labels, and ensures high-contrast readability on the worry input field. |

---

<a id="en-under-the-hood"></a>

## 🎨 Under the Hood

- **Rendering Pipeline**: Pure `SwiftUI` (`TimelineView`, `Canvas`, `MeshGradient`) with perceptual color mixing (`Color.mix(with:by:in: .perceptual)`) for smooth thermal transitions from cool icy blue to warm golden sunlight as the snowball melts.
- **Audio Architecture**: `@Observable` `BackgroundMusicPlayer` backed by a dedicated Swift Concurrency `actor AudioEngine` so `AVAudioSession` setup and DSP synthesis never block the `MainActor`. Automatically pauses/resumes with `ScenePhase`, handles iOS/visionOS audio interruptions, and mixes gracefully with other audio via `.mixWithOthers`.
- **Zero External Assets Required**: Both the snowball visuals and the soothing ambient soundtrack are generated procedurally in code.

---

<a id="en-structure"></a>

## 🗂️ Project Structure

```text
煩惱融化所/
├── 煩惱融化所.xcodeproj/
├── screenshots/
│   ├── 01-home.png                 # Initial home screen
│   ├── 02-input.png                # Typing a worry
│   ├── 03-melting-start.png        # Melting begins (57s left)
│   ├── 04-melting-progress.png     # Melting in progress (15s left)
│   └── 05-healed.png               # Comforting quote after melting
└── 煩惱融化所/
    ├── MyApp.swift                 # App entry point (@main)
    ├── ContentView.swift           # 3-step healing flow & 3×3 MeshGradient night sky
    ├── RealisticSnowballView.swift # Multi-layer Canvas snowball & melting physics
    ├── SnowfallView.swift          # Parallax snowfall particle overlay
    ├── BackgroundMusicPlayer.swift # @Observable audio controller & Accelerate DSP synth
    └── Assets.xcassets/            # App icon & accent assets
```

---

<a id="en-getting-started"></a>

## 🚀 Getting Started

1. **Clone the repository**
   ```bash
   git clone https://github.com/linhung2222/WorryMelter.git
   cd WorryMelter
   ```
2. **Open in Xcode**
   - Double-click `煩惱融化所.xcodeproj` to open the project in Xcode.
3. **Run the app**
   - Select an iPhone, iPad, Mac, or Apple Vision Pro simulator/device target and press `⌘R`.
4. **Optional: Use your own background music**
   - Add an audio file named `bgm.m4a` (or `.mp3`, `.wav`, `.aac`) to the app bundle; `BackgroundMusicPlayer` will automatically use it instead of the built-in synthesizer.

---

<br />

<a id="chinese"></a>

<div align="center">

# ❄️ 煩惱融化所 · Worry Melter

### *把煩惱封存進一顆雪球，靜靜看著它融化，讓心重新輕盈起來。* ✨

<p>
  <img src="https://img.shields.io/badge/Swift-5-F05138?style=for-the-badge&logo=swift&logoColor=white" alt="Swift 5" />
  <img src="https://img.shields.io/badge/SwiftUI-Canvas%20%26%20MeshGradient-007AFF?style=for-the-badge&logo=apple&logoColor=white" alt="SwiftUI" />
  <img src="https://img.shields.io/badge/支援平台-iOS%20%7C%20iPadOS%20%7C%20macOS%20%7C%20visionOS-3B3478?style=for-the-badge&logo=apple&logoColor=white" alt="支援平台" />
  <img src="https://img.shields.io/badge/音訊合成-Accelerate%20DSP-1DA1F2?style=for-the-badge&logo=applemusic&logoColor=white" alt="Accelerate DSP 音訊" />
  <img src="https://img.shields.io/badge/第三方套件-零依賴-20B2AA?style=for-the-badge" alt="零第三方依賴" />
</p>

<p>
  <a href="#english"><strong>🌐 English</strong></a> &nbsp;|&nbsp; <strong>繁體中文</strong>
</p>

<p>
  <a href="#zh-screenshots">📸 畫面預覽</a> &nbsp;·&nbsp;
  <a href="#zh-features">✨ 功能特色</a> &nbsp;·&nbsp;
  <a href="#zh-under-the-hood">🎨 技術亮點</a> &nbsp;·&nbsp;
  <a href="#zh-structure">🗂️ 專案結構</a> &nbsp;·&nbsp;
  <a href="#zh-getting-started">🚀 快速開始</a>
</p>

</div>

---

## 🌙 專案簡介

**煩惱融化所** 是一款以純 **SwiftUI**、**AVFoundation** 與 **Accelerate** 打造的靜心療癒應用程式——**完全零第三方套件依賴**，且不需任何靜態圖片材質素材。

當心裡有放不下的煩心事時，試著把它寫下來並封存進一顆立體手捏雪球中。接下來的 60 秒裡，伴隨緩緩流動的極光夜色、輕柔細雪與即時合成的舒緩鋼琴環境音，看著煩惱在雪球裡逐漸變小、化作滴落的水珠、泛起漣漪與微霧消散，最後收下一句為你準備的暖心話語。

---

<a id="zh-screenshots"></a>

## 📸 畫面預覽

| 1. 靜謐開場 | 2. 寫下煩惱 | 3. 封存開始融化 | 4. 逐漸消融 | 5. 收下暖心語錄 |
| :---: | :---: | :---: | :---: | :---: |
| <img src="screenshots/01-home.png" width="180" alt="主畫面" /> | <img src="screenshots/02-input.png" width="180" alt="輸入煩惱" /> | <img src="screenshots/03-melting-start.png" width="180" alt="雪球開始融化" /> | <img src="screenshots/04-melting-progress.png" width="180" alt="雪球融化中" /> | <img src="screenshots/05-healed.png" width="180" alt="療癒結語" /> |
| *在寧靜飄雪夜色下等待封存的完整雪球* | *寫下讓你煩心的事，點選封存進雪球* | *煩惱浮印於雪球內，融水開始凝聚滴落* | *雪球縮小下塌，化為水窪、漣漪與水霧* | *煩惱歸零，獲得一句溫柔的療癒金句* |

---

<a id="zh-features"></a>

## ✨ 功能特色

| 類別 | 特色說明 |
| :--- | :--- |
| 🧘 **三步驟療癒儀式** | **寫下並封存 → 60 秒融化靜心倒數 → 隨機暖心結語**，以等寬數字呈現穩定倒數節奏，帶來純粹不受干擾的釋放體驗。 |
| ❄️ **純程式繪製擬真雪球** | 完全使用 SwiftUI `Canvas` 繪製 7 層光影與材質：3D 球面光照、絲絨粉雪斑塊、半球法向雪粒、冰晶微光、重力下塌變形、濕潤高光與滑落水痕、三階段滴落水珠、同心圓水波漣漪、雪球水窪倒影與上升水霧。 |
| 🌌 **流動極光夜色背景** | 採用 3×3 `MeshGradient` 動態控制點，以 28 秒為週期在「靜謐靛夜」、「微光紫霧」、「深海極光」、「暮色暖紫」四組夜色盤間進行感知色彩平滑過渡。 |
| 🌨️ **細緻景深飄雪** | 透過固定種子 `SplitMix64` 偽亂數產生 38 顆不同景深的雪花，結合微風漂移、正弦左右擺盪、邊緣淡入淡出、前景放射狀柔焦光暈與夜光閃爍效果。 |
| 🎵 **即時合成療癒背景音樂** | 透過 **Accelerate (`vDSP` / `vForce`)** 向量化運算，即時合成 32 秒無縫循環的 F 大調（60 BPM）16-bit PCM 立體聲環境音樂：包含溫暖低音、低頻呼吸調變（LFO）鋪底和弦、毛氈鋼琴／鋼片琴旋律、循環立體聲殘響與 `tanh` 暖色軟飽和處理；亦可放入自訂 `bgm` 音檔（`.m4a` / `.mp3` / `.wav` / `.aac`）自動取代。 |
| ♿ **完整輔助使用支援** | 全面偵測 `accessibilityReduceMotion`（減少動態效果）以切換靜態低干擾呈現，提供 VoiceOver 語音標籤，並強制輸入框維持淺色高對比可讀性。 |

---

<a id="zh-under-the-hood"></a>

## 🎨 技術亮點

- **多圖層繪圖與感知混色**：結合 `TimelineView`、`Canvas` 與 `Color.mix(with:by:in: .perceptual)`，在融化過程中自然將環境光暈與雪面光照從冷冽冰藍過渡至溫暖金光。
- **非同步音訊架構**：以 `@Observable` `BackgroundMusicPlayer` 搭配獨立 Swift Concurrency `actor AudioEngine`，將音訊工作階段啟用與 WAV 合成移出 `MainActor`，徹底避免畫面掉幀；並支援前景／背景自動暫停恢復、音訊中斷處理與 `.mixWithOthers` 友善混音。
- **零素材純程式碼美學**：從雪球每一顆細雪反光到 32 秒立體聲環境樂曲，皆由 Swift 原生框架即時運算生成。

---

<a id="zh-structure"></a>

## 🗂️ 專案結構

```text
煩惱融化所/
├── 煩惱融化所.xcodeproj/
├── screenshots/
│   ├── 01-home.png                 # 初始主畫面
│   ├── 02-input.png                # 輸入煩惱文字
│   ├── 03-melting-start.png        # 開始融化（剩餘 57 秒）
│   ├── 04-melting-progress.png     # 融化進行中（剩餘 15 秒）
│   └── 05-healed.png               # 融化完成療癒金句
└── 煩惱融化所/
    ├── MyApp.swift                 # 應用程式進入點 (@main)
    ├── ContentView.swift           # 三步驟療癒流程與 3×3 MeshGradient 夜色背景
    ├── RealisticSnowballView.swift # 多圖層 Canvas 擬真雪球與物理融化特效
    ├── SnowfallView.swift          # 多景深細緻飄雪粒子層
    ├── BackgroundMusicPlayer.swift # @Observable 音樂播放器與 Accelerate DSP 合成器
    └── Assets.xcassets/            # App 圖示與色彩資源
```

---

<a id="zh-getting-started"></a>

## 🚀 快速開始

1. **下載專案**
   ```bash
   git clone https://github.com/linhung2222/WorryMelter.git
   cd WorryMelter
   ```
2. **使用 Xcode 開啟**
   - 點擊開啟 `煩惱融化所.xcodeproj`。
3. **執行 App**
   - 選擇 iPhone、iPad、Mac 或 Apple Vision Pro 模擬器／實機目標，按下 `⌘R` 即可體驗。
4. **選用：替換自訂背景音樂**
   - 只要將命名為 `bgm.m4a`（或 `.mp3`、`.wav`、`.aac`）的音訊檔案加入專案 Bundle，`BackgroundMusicPlayer` 便會自動優先播放該音軌。

---

<div align="center">

<sub>Made with ❄️ & SwiftUI · <a href="#english">⬆️ Back to Top (English)</a> · <a href="#chinese">⬆️ 回到中文版頂部</a></sub>

</div>
