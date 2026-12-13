# 许可说明、发行版非商用声明与免责声明 / License, Non-Commercial Release Notice & Disclaimer

## 1. 源码开源许可与上游致谢（MIT License）
- **TouchBar OS** 是基于优秀开源项目 **[MTMR (My TouchBar My Rules)](https://github.com/Toxblh/MTMR)**（Copyright © 2018 Anton Palgunov / `Toxblh` 及社区贡献者，MIT License）深度重构与二次开发的衍生项目。
- 本仓库源代码完整保留上游 MTMR 的 **MIT License**（详见 [LICENSE](LICENSE) 与 [NOTICE](NOTICE)）。

## 2. 官方预编译发行版与品牌资产非商用声明
- 官方发布的预编译安装包（`TouchBar-OS-*.dmg` / `TouchBar OS.app`）及 **TouchBar OS 专属原创品牌图标、官网视觉与展示设计资产**，面向所有个人用户免费提供，**仅限个人学习、日常自用与非商业交流**。
- **未经创作者书面授权，禁止将官方预编译安装包或品牌图标用于商业转售、付费捆绑、套壳倒卖或以官方名义进行商业分发**。

## 3. 免责声明 / Disclaimer
- **无官方隶属关系**：本项目为独立开源社区作品，与 **Apple Inc.** 无任何官方隶属、赞助或背书关系。`macOS`、`MacBook Pro`、`Touch Bar`、`Apple Music`、`iPhone` 为 Apple Inc. 注册商标。
- **系统底层接口风险**：Force Touch 多脉冲震动、Touch Bar 常亮防黑屏、媒体状态同步等特性依赖 macOS 底层与非公开框架，未来 macOS 系统升级可能导致部分功能需要重新适配。
- **社区自签名构建**：当前 v2.1 开源版本为社区自签名包（尚未购买 Apple Developer 公证证书），首次运行需执行 `xattr -cr "/Applications/TouchBar OS.app"` 放行，仓库全部源码公开可审计。
- **按原样提供（AS-IS）**：本软件依 MIT 协议按“现状”提供，不附带任何明示或默示担保；使用者自行评估并承担安装与配置风险。

---

## English Summary
- **Source Code**: Derived from **[MTMR](https://github.com/Toxblh/MTMR)** under the **MIT License** (see [LICENSE](LICENSE) and [NOTICE](NOTICE)).
- **Prebuilt Releases & Brand Assets**: Official prebuilt DMG binaries (`TouchBar-OS-*.dmg`) and original **TouchBar OS** logo/artwork are free for personal, educational, and non-commercial use. Unauthorized commercial redistribution, repackaging, or reselling of the official binaries or brand assets is not permitted.
- **Disclaimer**: Not affiliated with or endorsed by Apple Inc. Hardware enhancements rely on private macOS frameworks and are provided **"AS IS"** without warranty of any kind.
