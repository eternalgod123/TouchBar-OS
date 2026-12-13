# TouchBar OS v2.1.0 — 正式发布说明 / Release Notes

> **开源致谢 / Upstream Attribution**
> **TouchBar OS** 基于开源项目 **[MTMR (My TouchBar My Rules)](https://github.com/Toxblh/MTMR)**（Anton Palgunov / MIT License）深度重构与二次开发，完整保留上游 MIT 许可证与原作者版权声明。

---

## 亮点速览 / Highlights

1. **居中无灰边 Dock + 紧贴式双灵动岛复合簇**：彻底去除主 Dock 与「常用」次级 Dock 两侧灰边，灵动岛间距 `0–16 pt` 自由微调。
2. **A+B 合体内容海报音乐胶囊 + 原生次级播控栏**：适配 Apple Music / 喜马拉雅，播放时双槽合体显示真实专辑海报，暂停后优雅停留 10 秒再隐藏；点开即享整条 `1004×30` 播控条与手指拖进度条。
3. **最右侧智能边缘按键 + 长按滑选应用抽屉**：轻点一键显示桌面；长按向左拖动直接拉出次级应用抽屉，跟手高亮、松手秒切。
4. **P1 应用专属动态 Touch Bar**：可选开启 **浏览器**（Safari / Chrome / Arc / Edge）、**访达**（Finder）、**视频观影**（B 站 / 抖音 / IINA / VLC）专属快捷栏，随时一键 `[⌂ 主栏]` 返回。
5. **OLED 壁纸引擎 & 独立硬件级 OLED 调光**：内置 6 款 OLED 壁纸 + 本地自定义图片 + `15%–100%` 独立压暗实时热同步。
6. **物理按键级多脉冲震动引擎**：常驻热执行器、休眠自动恢复、5 种波形（机械双段 / 高强双峰 / 滚轮刻度 / 自定义毫秒脉冲）。
7. **可切换实体互动桌宠工坊**：4 只内置互动桌宠 + 自定义 PNG 精灵 + 听歌戴耳机打节拍 / 低电量提醒 / 整点彩带报时。
8. **6 标签极简设置中心**：顶部全局 1:1 实时镜像 + 左侧 6 栏导航，将实时状态诊断与开发调试统一收纳至「系统设置与调试」。

---

## 下载与校验 / Download & Checksums

| 文件 | 大小 | SHA-256 |
| :--- | :--- | :--- |
| **`TouchBar-OS-2.1.dmg`** | `5.70 MB (5,980,184 bytes)` | `0335bd71694d5dd70614c823089787630d14e18807fa8e1e68385eb24d827895` |

### 首次安装提示（自签名社区版本）
拖入 `Applications` 后若 macOS 提示未验证开发者，请执行：
```bash
xattr -cr "/Applications/TouchBar OS.app"
open "/Applications/TouchBar OS.app"
```

---

### 发行版非商用与免责声明
- **源码许可**：基于 [MTMR](https://github.com/Toxblh/MTMR)（MIT License），完整保留上游版权声明。
- **发行版非商用声明**：本官方预编译 DMG 安装包与 `TouchBar OS` 品牌图标/视觉资产**仅供个人学习、日常自用与非商业交流**，未经创作者授权禁止商业转售或二次付费打包。
- **免责声明**：本项目与 Apple Inc. 无官方隶属关系，按“现状（AS-IS）”提供，详见 [DISCLAIMER.md](DISCLAIMER.md)。
