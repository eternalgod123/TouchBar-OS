<div align="center">

<img src="../assets/touchbar-os-logo.png" width="124" height="124" alt="TouchBar OS Logo" />

# TouchBar OS

**A Flagship OLED Desktop Experience for the MacBook Touch Bar**
*Deeply redesigned on top of [MTMR (My TouchBar My Rules)](https://github.com/Toxblh/MTMR)*

<p>
  <a href="../../README.md">🇨🇳 简体中文</a> &nbsp;·&nbsp;
  <strong>🇺🇸 English</strong> &nbsp;·&nbsp;
  <a href="README.fr.md">🇫🇷 Français</a>
</p>

<p>
  <a href="../../RELEASE_NOTES_v2.1.md"><img src="https://img.shields.io/badge/Release-v2.1.0-0a84ff?style=for-the-badge" alt="Release v2.1.0" /></a>
  <a href="https://github.com/Toxblh/MTMR"><img src="https://img.shields.io/badge/Based%20on-MTMR%20(MIT)-5e5ce6?style=for-the-badge" alt="Based on MTMR" /></a>
  <img src="https://img.shields.io/badge/macOS-13.0%2B%20Apple%20Silicon-1c1c1e?style=for-the-badge" alt="macOS 13+" />
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/Code-MIT%20License-30d158?style=for-the-badge" alt="MIT License" /></a>
  <a href="../../DISCLAIMER.md"><img src="https://img.shields.io/badge/Release%20Binary-Non--Commercial-ff9f0a?style=for-the-badge" alt="Non-Commercial Release" /></a>
</p>

</div>

---

> ### Upstream Attribution
> **TouchBar OS** is an independent open-source derivative of **[MTMR (My TouchBar My Rules)](https://github.com/Toxblh/MTMR)** (Copyright © 2018 Anton Palgunov / `Toxblh` & contributors, MIT License). All upstream notices are faithfully preserved in [LICENSE](../../LICENSE) and [NOTICE](../../NOTICE).

## Hardware Renders (`1004 × 30 pt`)

![Main Touch Bar with Apple Glass Dock and Liquid-Art Music Capsule](../assets/basicview-wallpaper-aurora.png)
![Secondary Apple-Native Glass Custom Dock](../assets/secondary-apple-dock.png)
![Native Touch Bar Music Secondary Control Bar](../assets/music-secondary-menu.png)
![Safari Contextual Touch Bar](../assets/contextual-browser-bar.png)

## Key Highlights
- **Apple-Native Floating Glass Dock**: Custom pure-native `AppleTouchBarDockScrollerView` replaces `NSScrollView`, permanently eliminating macOS's dark edge-fade masks with 60fps inertial scrolling and crisp running dots.
- **Liquid-Art Music Capsule & Secondary Control Bar**: Merges both Dynamic Island slots into a softly blurred scrolling album poster while playing (with 10s post-pause grace retention), expanding into a full `1004×30` scrubber & multi-player bar.
- **OLED Wallpapers, 33:1 Cropper & Keep-Awake**: 6 OLED themes + drag-and-drop `33:1` visual strip cropper (`2008×60 @2x`) + independent OLED dimming + automatic prevention of macOS's 60s Touch Bar blackout while the main display is awake.
- **Multi-Pulse Force Touch Haptics & Zero-Lag Touch**: Warm persistent actuator, sleep/wake auto-recovery, 5 tactile waveforms (Mechanical, Overclocked, Dial, Custom), and non-blocking touch recognition.
- **Interactive Pet Workshop & Per-App Contextual Bars**: 4 built-in interactive pets + custom PNG workshop + opt-in contextual bars for Browsers, Finder, and Video players.
- **6-Tab Studio Console**: Sticky 1:1 live mirror, zero-restart hot sync, GitHub Token login, and one-click JSON config backup.

## Quick Install (`macOS 13+ · Apple Silicon`)
1. Download **`TouchBar-OS-2.1.dmg`** (`5.70 MB`) from Releases (verify SHA-256 in [SHA256SUMS.txt](../../SHA256SUMS.txt)).
2. Drag **`TouchBar OS.app`** into `/Applications`.
3. First launch (ad-hoc signed open-source community build):
   ```bash
   xattr -cr "/Applications/TouchBar OS.app"
   open "/Applications/TouchBar OS.app"
   ```

## Contributing, License & Disclaimer
- **Contributing**: See [CONTRIBUTING.md](../../CONTRIBUTING.md), [CODE_OF_CONDUCT.md](../../CODE_OF_CONDUCT.md), and [CI Workflow](../../.github/workflows/ci.yml).
- **Source Code**: Licensed under **[MIT License](../../LICENSE)** (preserving upstream MTMR attribution in [NOTICE](../../NOTICE)).
- **Prebuilt Releases & Brand Assets**: Official prebuilt DMG binaries (`TouchBar-OS-*.dmg`) and original `TouchBar OS` artwork are free for personal and non-commercial use; unauthorized commercial redistribution or reselling is prohibited.
- **Disclaimer**: Not affiliated with Apple Inc.; provided **"AS IS"**. See [DISCLAIMER.md](../../DISCLAIMER.md).
