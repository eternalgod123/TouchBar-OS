<div align="center">

<img src="docs/assets/touchbar-os-logo.png" width="124" height="124" alt="TouchBar OS Logo" />

# TouchBar OS

**让 MacBook Touch Bar 重获新生的现代 OLED 交互桌面系统**
*A flagship macOS Touch Bar experience — deeply redesigned on top of [MTMR](https://github.com/Toxblh/MTMR)*

<p>
  <strong>🇨🇳 简体中文</strong> &nbsp;·&nbsp;
  <a href="docs/i18n/README.en.md">🇺🇸 English</a> &nbsp;·&nbsp;
  <a href="docs/i18n/README.fr.md">🇫🇷 Français</a>
</p>

<p>
  <a href="RELEASE_NOTES_v2.1.md"><img src="https://img.shields.io/badge/Release-v2.1.0-0a84ff?style=for-the-badge" alt="Release v2.1.0" /></a>
  <a href="https://github.com/Toxblh/MTMR"><img src="https://img.shields.io/badge/Based%20on-MTMR%20(MIT)-5e5ce6?style=for-the-badge" alt="Based on MTMR" /></a>
  <a href="#-系统支持与下载安装"><img src="https://img.shields.io/badge/macOS-13.0%2B%20Apple%20Silicon-1c1c1e?style=for-the-badge" alt="macOS 13+" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/Code-MIT%20License-30d158?style=for-the-badge" alt="MIT License" /></a>
  <a href="DISCLAIMER.md"><img src="https://img.shields.io/badge/Release%20Binary-Non--Commercial-ff9f0a?style=for-the-badge" alt="Non-Commercial Release" /></a>
</p>

<p>
  <a href="#-实机渲染画廊">实机画廊</a> ·
  <a href="#-核心特性总览">核心特性</a> ·
  <a href="#-应用专属动态栏">应用适配</a> ·
  <a href="#-系统支持与下载安装">下载安装</a> ·
  <a href="#-参与贡献与社区协作">参与贡献</a> ·
  <a href="#-许可非商用声明与免责">许可与免责</a>
</p>

</div>

---

> ### 开源溯源与上游致谢 · Upstream Attribution
> **TouchBar OS** 是基于优秀开源项目 **[MTMR (My TouchBar My Rules)](https://github.com/Toxblh/MTMR)**（原作者 **Anton Palgunov / `Toxblh`** 及社区贡献者，MIT License）深度二次开发与体验重构的独立发行版。
> 本项目完整保留上游 MTMR 的核心脉络、配置兼容与原作者版权声明（详见 [LICENSE](LICENSE) 与 [NOTICE](NOTICE)），向原作者与上游社区致敬。

---

## ✨ 实机渲染画廊

> 以下画面均为 `TouchBar OS` 原生 `AppKit / CoreAnimation` 引擎在 **`1004 × 30 pt`** 实体 Touch Bar 尺寸下的真实渲染输出：

#### 1. 主界面：极光 OLED 壁纸 · 苹果原生悬浮玻璃 Dock · 柔光海报音乐灵动岛 · 无框音符键
<p align="center">
  <img src="docs/assets/basicview-wallpaper-aurora.png" width="100%" alt="Main Touch Bar with Apple Glass Dock and Liquid-Art Music Capsule" />
</p>

#### 2. 「常用」次级自定义应用 Dock：统一苹果原生亮面磨砂玻璃托盘（零系统黑灰渐变边）
<p align="center">
  <img src="docs/assets/secondary-apple-dock.png" width="100%" alt="Secondary Apple-Native Glass Custom Dock" />
</p>

#### 3. 原生级音乐次级播控栏：当前播放器自动变形曲目卡 · 均衡播控 · 手指直拖进度条
<p align="center">
  <img src="docs/assets/music-secondary-menu.png" width="100%" alt="Native Touch Bar Music Secondary Control Bar" />
</p>

#### 4. 应用专属动态栏（Safari / Chrome 浏览器模式示例，左置 `[⌂ 主栏]` 一键返回）
<p align="center">
  <img src="docs/assets/contextual-browser-bar.png" width="100%" alt="Safari Contextual Touch Bar" />
</p>

#### 5. iPhone 远程媒体接续胶囊 & 实体互动桌宠（听歌自动戴耳机打节拍）
| iPhone 远程媒体接续（一键唤起 iPhone 镜像） | 实体互动桌宠（音乐播放自动戴耳机联动） |
| :---: | :---: |
| <img src="docs/assets/iphone-continuity-capsule.png" alt="iPhone Continuity Capsule" /> | <img src="docs/assets/pet-music-headphones-event.png" alt="Interactive Pet Music Event" /> |

---

## 🚀 核心特性总览

<table>
  <tr>
    <td width="50%" valign="top">
      <h4>🪟 苹果原生悬浮玻璃 Dock（自研零黑边滚动）</h4>
      主 Dock 与「常用」次级 Dock 均采用通透亮面磨砂玻璃托盘与苹果原生运行圆点；自研纯原生 <code>AppleTouchBarDockScrollerView</code> 替换系统 <code>NSScrollView</code>，彻底根除未触底侧的暗灰渐变边，60fps 顺滑惯性滚动且零误触。
    </td>
    <td width="50%" valign="top">
      <h4>🎵 柔光海报音乐胶囊 & 原生次级播控</h4>
      适配 Apple Music 与喜马拉雅，播放时双胶囊合二为一展示柔光流动专辑海报，暂停/播完后优雅停留 10 秒再自动隐藏；点开即享整条 <code>1004×30</code> 播控条、手指拖进度条与后台播放器切换。
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h4>🌌 OLED 壁纸 · 33:1 裁剪器 · 常亮防黑屏</h4>
      内置 6 款 OLED 主题 + 拖拽/原生选图 <code>33:1</code> 可视化取景裁剪（2008×60 视网膜输出）；独立 OLED 亮度调节，并默认禁用苹果 60 秒自动暗屏/黑屏（主屏息屏时自动随系统休眠）。
    </td>
    <td width="50%" valign="top">
      <h4>📳 物理按键级多脉冲震动 & 零卡顿直触引擎</h4>
      独立 <code>.userInteractive</code> 常驻热执行器 + 睡眠唤醒自动重连 + 5 种波形（机械双段 / 高强双峰 / 滚轮刻度 / 自定义毫秒延迟）；纯水平防误触滤波与异步派发彻底告别卡顿与误触。
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h4>🐾 实体互动桌宠工坊</h4>
      内置 4 款互动桌宠（像素橘猫 / 赛博柴犬 / 果冻史莱姆 / 霓虹鸭）+ 自定义 PNG 精灵工坊；支持触控抛球、投喂涨亲密度、听歌戴耳机、低电量提醒与整点彩带报时。
    </td>
    <td width="50%" valign="top">
      <h4>🎛️ 6 标签极简控制台 + 账号登录 + 1:1 实时镜像</h4>
      告别手写 <code>items.json</code>！顶部全局常驻 1:1 实时 Touch Bar 镜像，改动毫秒级热同步；支持 <strong>GitHub Token 零服务器登录</strong>、一键配置备份导出与自有服务器扩展口。
    </td>
  </tr>
</table>

---

## 🧩 应用专属动态栏

在 **TouchBar OS → 应用专属适配** 按需开关（默认全部关闭，不打扰主栏使用），所有专属栏左侧均常驻 **`[⌂ 主栏]`** 一键返回：

- **🌐 浏览器效率栏**（Safari / Chrome / Arc / Edge / Firefox）：`后退` · `前进` · `新建标签` · `关标签` · `地址栏` · `刷新` · `-5s / 播停 / +5s` · `全屏`
- **📁 访达文件栏**（Finder）：`快速预览` · `重命名` · `新建夹` · `图标 / 列表 / 分栏视图` · `简介` · `移到废纸篓`
- **🎬 视频观影栏**（B 站 / 抖音 / IINA / VLC / QuickTime）：`-5s` · `播放/暂停` · `+5s` · `静音` · `音量- / 音量+` · `全屏`

---

## 📦 系统支持与下载安装

| 项目 | 规格与校验 |
| :--- | :--- |
| **支持系统** | macOS 13.0 Ventura / 14 Sonoma / 15 Sequoia 及以上 |
| **适配机型** | Apple Silicon（M1 / M2 13" MacBook Pro 带 Touch Bar，`arm64` 原生构建） |
| **安装包** | **`TouchBar-OS-2.1.dmg`** — `5.70 MB (5,980,184 bytes)` |
| **SHA-256** | `0335bd71694d5dd70614c823089787630d14e18807fa8e1e68385eb24d827895`（见 [SHA256SUMS.txt](SHA256SUMS.txt)） |

### 方式一：下载 DMG 一键安装（推荐）
1. 前往 **[GitHub Releases](../../releases)** 下载 **`TouchBar-OS-2.1.dmg`**。
2. 双击 DMG，将 **`TouchBar OS.app`** 拖入 `Applications`（应用程序）。
3. 开源社区自签名版首次启动若提示“无法验证开发者”，在终端执行一次即可放行：
   ```bash
   xattr -cr "/Applications/TouchBar OS.app"
   open "/Applications/TouchBar OS.app"
   ```
4. 按需在 **系统设置 → 隐私与安全性 → 辅助功能** 中勾选 `TouchBar OS`，即可畅享全部快捷键与专属应用适配。

### 方式二：从源码编译构建
```bash
python3 app/test_studio.py
./packaging/build_studio.sh
# 构建产物输出至 dist/TouchBar OS.app 与 dist/TouchBar-OS-2.1.dmg
```

---

## 🤝 参与贡献与社区协作

欢迎提交 Bug 反馈、功能提案或代码 PR，一起把 MacBook Touch Bar 做到极致：

- **提交议题（Issues）**：使用 [Bug 反馈模板](.github/ISSUE_TEMPLATE/bug_report.md) 或 [功能建议模板](.github/ISSUE_TEMPLATE/feature_request.md)
- **提交代码（Pull Requests）**：请先阅读 [贡献指南 (CONTRIBUTING.md)](CONTRIBUTING.md) 与 [行为准则 (CODE_OF_CONDUCT.md)](CODE_OF_CONDUCT.md)，PR 提交时会自动触发 [GitHub Actions CI 工作流](.github/workflows/ci.yml) 验证测试与合规检查
- **版本记录**：查看 [CHANGELOG.md](CHANGELOG.md) 与 [RELEASE_NOTES_v2.1.md](RELEASE_NOTES_v2.1.md)

### 贡献者与致谢 / Contributors
- **上游引擎原作者**：**[Anton Palgunov (`Toxblh`)](https://github.com/Toxblh/MTMR)** 及全体 MTMR 开源社区贡献者
- **TouchBar OS 创作者与深度重构**：**[@eternalgod123](https://github.com/eternalgod123)** 及所有参与测试、反馈与提交 PR 的社区贡献者

---

## 💛 赞助支持与未来规划

**TouchBar OS 开源核心永久免费**。如果这个项目让你的 MacBook Touch Bar 重新成为桌面焦点，欢迎自愿赞助支持持续更新：

- **开源免费核心（v2.1 全部解锁）**：苹果原生玻璃 Dock、柔光海报音乐胶囊、OLED 壁纸与 33:1 裁剪器、常亮防黑屏、多脉冲震动、互动桌宠工坊、应用专属栏与 1:1 实时控制台。
- **自愿赞助 / 爱发电**：用于补贴 Apple Developer 年度公证证书（未来双击即装免 `xattr`）与官网高速分发服务器。
- **未来 Pro 扩展预留（不影响开源核心）**：云端配置同步、官方公证自动更新与更多联动主题桌宠包。

---

## 📄 许可、非商用声明与免责

- **源代码许可**：本仓库源码遵循 **[MIT License](LICENSE)**，并完整保留上游 MTMR 版权声明（见 [NOTICE](NOTICE)）。
- **官方预编译发行版与品牌资产非商用声明**：官方发布的预编译安装包（`TouchBar-OS-*.dmg`）与原创 `TouchBar OS` 图标/视觉资产**仅供个人学习与非商业免费使用**；未经授权禁止倒卖、商业转售或二次付费打包。
- **免责声明**：本项目与 Apple Inc. 无任何官方隶属关系；部分硬件增强特性使用 macOS 底层接口，按“现状（AS-IS）”提供。完整条款请阅读 **[DISCLAIMER.md](DISCLAIMER.md)**。
