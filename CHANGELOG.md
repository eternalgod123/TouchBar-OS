# Changelog

All notable changes to **TouchBar OS** (derived from [MTMR](https://github.com/Toxblh/MTMR), MIT License) are documented in this file.

## [2.1.0] - 2026-12-14

### Added
- **Brand Identity & Upstream MIT Attribution**: Officially branded as **TouchBar OS**, with full upstream MIT attribution to [MTMR (My TouchBar My Rules)](https://github.com/Toxblh/MTMR) in `LICENSE`, `NOTICE`, `README.md`, and the app Settings Center.
- **P1 Per-App Contextual Touch Bars (`ContextualAppBar.swift`)**:
  - Opt-in dynamic Touch Bar adaptation for **Browsers** (Safari / Chrome / Arc / Edge / Firefox), **Finder**, and **Video Players** (IINA / VLC / QuickTime / Bilibili / Douyin).
  - Every contextual bar includes a persistent `[⌂ 主栏]` button to return to the primary Touch Bar immediately.
- **Right-Edge Smart Hold + Slide-Left App Drawer**:
  - Quick tap on the rightmost edge key triggers Show Desktop (or user-configured action).
  - Hold and drag left across the OLED strip to summon a live secondary app drawer, sliding continuously to highlight and switch apps on release.
- **6-Tab Minimalist Settings Center (`app/index.html`)**:
  - Sticky global **1:1 real-time Touch Bar mirror** across all tabs.
  - Clean left sidebar organizing controls into 6 focused tabs: `1:1 实时工作台`, `外观与壁纸`, `应用专属适配`, `互动桌宠工坊`, `触感与手势`, and `系统设置与调试` (consolidating diagnostics, JSON stream, upstream credits, and Sponsor/Pro reservation).
- **A+B Hybrid Music Playback Capsule & Native Secondary Control Bar**:
  - Merges both capsule slots into a full-bleed GPU-scrolling content poster (`156×26 pt`) when Apple Music or Ximalaya plays, retaining cleanly for 10s after pause/track end.
  - Tap to open a `1004×30 pt` native music control bar where the active player pill morphs into the leading `[Cover + Track Name]` card, with balanced `44-50-44` transport buttons, finger-scrubbable progress bar, and inactive background players re-sorted to the trailing edge.
- **iPhone Remote Media Continuity Capsule**:
  - Surfaces remote iPhone Live Activity playback on Touch Bar with one-tap launch into macOS iPhone Mirroring.
- **OLED Wallpaper Engine & Independent Brightness Control**:
  - 6 built-in OLED themes (`Pure OLED`, `Aurora Flow`, `Sunset Cyber`, `Midnight Ocean`, `Sakura Mist`, `Matrix Grid`) + custom local image upload, opacity slider, and `15%–100%` pass-through OLED dimming.
- **Warm-Actuator Multi-Pulse Haptic Engine**:
  - Dedicated `.userInteractive` serial queue, persistent warm `MTActuator`, sleep/wake auto-recovery, 18ms debounce, and 5 waveform presets (`Standard`, `Mechanical`, `Overclocked`, `Dial`, `Custom`).
- **Switchable Interactive Touch Bar Pet Plugin & Workshop**:
  - 4 built-in pets + custom PNG sprite workshop + live special events (music headphones beat sync, low-battery alert, hourly confetti celebration).
- **Standalone OLED Official Website (`website/index.html`)**:
  - Zero-dependency static site ready to deploy to any Nginx/Caddy server with interactive Touch Bar mode preview, direct DMG download, and Sponsor/Pro section.

### Changed
- **Borderless Center Dock & Dock-Hugging Capsules**: Eliminated grey side edges on both the main Dock and secondary「常用」Dock; capsules hug the Dock at user-tunable `0–16 pt` spacing.
- **Frameless Music Launcher Logo**: Replaced boxed music launcher capsule with a clean borderless double-beamed musical note icon that auto-hides when no music app is active.
- **Circular Pill Rendering**: Switched circular frosted pause/play pill `cornerCurve` from `.continuous` to `.circular` to eliminate CoreAnimation cardinal tangent seam artifacts.
