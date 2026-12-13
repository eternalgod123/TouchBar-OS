# 参与贡献指南 / Contributing to TouchBar OS

欢迎所有热爱 MacBook Touch Bar 的开发者、设计师与折腾玩家一起共建 **TouchBar OS**！

## 1. 开发环境要求
- **硬件**：Apple Silicon MacBook Pro（13" M1 / M2 带 Touch Bar）
- **系统**：macOS 13.0+，已安装 Xcode Command Line Tools (`xcode-select --install`) 与 Python 3

## 2. 本地开发与验证流程
```bash
# 1. 运行 Python 控制台单元测试
python3 app/test_studio.py

# 2. 编译严格签名的 TouchBar OS.app 与 DMG（无需完整 Xcode）
./packaging/build_studio.sh
```

## 3. 提交规范（Conventional Commits）
- `feat:` 新增特性（如新应用专属栏、新音乐适配器、新桌宠事件）
- `fix:` 修复 Bug（触控、渲染、兼容问题）
- `ui:` Touch Bar 或 6 标签控制台界面精修
- `docs:` 文档、多语言或发布说明更新

## 4. 开源合规提醒
- 本项目源码基于 [MTMR](https://github.com/Toxblh/MTMR)（MIT License），所有 PR 必须保留 `LICENSE` 与 `NOTICE` 中的上游原作者版权声明；
- 请勿在 PR 中提交二进制安装包（`.dmg` / `.app`）、本地日志或个人 Token。
