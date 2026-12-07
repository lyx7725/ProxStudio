# ProxStudio

Desktop GUI for **Proxmark3 (RRG / Iceman)** on Windows, built with Flutter.  
面向 Windows 平台的 Proxmark3 (RRG / Iceman) 桌面图形前端，提供 IDE 风格多标签工作区、Mifare Classic 工作台、MCT 风格连续转储视图与全量命令中文索引交互终端。

## 核心特性

- **IDE 风格多标签工作台**
  - 左侧活动栏 + 可拖拽调宽侧边栏 + 顶部多标签页（支持中键关闭与开合过渡动画）+ 底部可展开交互终端。
  - 支持深色 / 浅色 / 跟随系统主题，内置微软雅黑 / 思源黑体 / 等线字体切换与窗口状态持久化。
- **Mifare Classic 工作台**
  - **读取卡片信息**：识别 UID、ATQA、SAK、容量类型（Mini / 1K / 2K / 4K）、PRNG 状态与 Magic Card 类型。
  - **自动还原密钥（Auto Key Recovery）**：自动串联密钥库验密（`hf mf fchk`）→ Weak PRNG（Nested）/ NACK 漏洞（Darkside）/ 加固扇区（Hardnested）多扇区遍历还原，并在终端实时展示所依据的漏洞策略。
  - **MCT 风格连续转储视图（默认）**：从 `Sector 00` 到末扇区连续浏览，尾块（Trailer）按 Key A / 访问控制位 / Key B 分色区分；支持单块读写与 `.bin` / `.eml` 转储及写回实体卡 / Magic 卡。
  - **格式化与安全分析**：支持标准数据块清零与 Gen1a 出厂格式化（`hf mf cwipe`），内置整卡安全分析报告导出（`.txt` / `.html`）。
- **命令中心与全协议工作台**
  - 自动解析 `proxmark3.exe --fulltext` 生成 900+ 官方命令树与中文简述，支持搜索高亮、吸顶分类、收藏与最近执行置顶、可视化参数表单构建。
  - 内置 LF 低频工作台、HF 通用工作台、批处理脚本编排（Pipeline）及历史转储快照对比（Diff）。
- **实时交互终端**
  - 支持命令流式输出、向运行中进程发送 `stdin` 文本与回车退出（如 `hf tune` / `lf search`），以及进程树级强制终止并自动重连恢复。

## 编译与运行

### 环境要求

- Windows 10 / 11 (x64)
- Flutter SDK (Windows desktop enabled) + Visual Studio Build Tools
- Proxmark3 RRG / Iceman 官方客户端（将客户端置于 `pm3_client\` 目录或在设置页中指定 `proxmark3.exe` 路径）

### 常用命令

```powershell
# 获取依赖
flutter pub get

# 运行测试
flutter test

# 构建 Windows Release 版本
flutter build windows --release
```

编译产物位于 `build\windows\x64\runner\Release\pm3_gui.exe`。

## License

MIT License
