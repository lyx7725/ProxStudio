# ProxStudio

**Unofficial Windows desktop GUI wrapper around the Proxmark3 (RRG / Iceman) CLI client
(`proxmark3.exe`), featuring an IDE-style Mifare Classic workbench, automated key recovery,
MCT-style continuous dump viewer, and interactive command catalog. Not affiliated with RRG
or the Iceman project. Precompiled client binaries are not included in this source repository.**

给官方 `proxmark3.exe`（RRG / Iceman）套了一层 IDE 风格的 Windows 桌面外壳，省去反复敲命令和翻参数表，直接做 Mifare Classic 自动还原密钥、连续转储读写和 900+ 官方命令检索交互。

---

## 这是什么

- **子进程管道封装，不重写底层协议**：底层直接拉起官方 `proxmark3.exe` 常驻会话，通过 `stdin` / `stdout` 管道收发指令并实时解析流式输出，不自己造 USB CDC 通信轮子，上游固件和客户端更新后可以直接接着用。
- **Mifare Classic 工作台**：把最常用的读卡、`自动还原密钥`（`hf mf fchk` + `Nested` / `Hardnested` / `Darkside`）、MCT 风格连续转储浏览、单块读写、`.bin` / `.eml` 导入导出和格式化收在一排紧凑工具栏里。
- **全量命令中心与交互终端**：启动时后台调 `proxmark3.exe --fulltext` 动态解析出当前客户端支持的 900+ 条命令，配中文说明和可视化参数表单；底部终端支持向运行中的持续命令（如 `hf tune`、`lf search`）发 `stdin` 输入、发回车退出或强杀进程树并自动重连。

预编译好的可直接运行版本放在本仓库的 **Releases** 页面；源码仓库里不含 `pm3_client` 二进制文件。

## 架构

```
ProxStudio UI (Flutter Windows)
   │  Activity Bar / 可拖拽侧边栏 / 多标签工作区 / 底部交互终端
   ▼
Pm3Provider (状态调度 & 自动密钥还原编排)
   │
   ├──▶ Pm3ProcessService ──stdin/stdout──▶ proxmark3.exe ──USB CDC (COMx)──▶ Proxmark3
   │      (workingDirectory 对齐 pm3.bat，rem 哨兵帧切分命令边界，taskkill /F /T 进程树清理)
   ├──▶ Pm3OutputParser      (剥离 ANSI 颜色码，解析 14a info / 2026 fchk 表格 / 块数据 / 还原进度)
   ├──▶ Pm3CommandRegistry   (解析 --fulltext 输出，生成分类命令树与参数表单项)
   └──▶ KeyStore / DumpFile / ReportService (密钥库 .dic、转储 .bin/.eml、整卡分析报告 .txt/.html)
```

- 启动 `proxmark3.exe` 时把工作目录切到客户端所在目录，行为与官方 `pm3.bat` 一致，确保客户端按相对路径加载 `dictionaries/`、`lualibs/` 和硬件资源文件时不会丢文件。
- 每条命令尾部追加 `rem __PM3_DONE_<ts>__` 哨兵标记用来精确判定单条命令何时跑完（该内部标记在 UI 终端里自动过滤，不污染输出）。
- 执行读卡、验密、自动还原密钥、格式化等操作时，底部输出终端自动滑出，实时打印当前走了哪条漏洞策略和底层原始命令。
- 遇到卡死在硬件侧或回车退不出的命令，「强制终止」会调 `taskkill /F /T /PID` 连同子进程树一起杀干净，再自动重连原 `COM` 口恢复在线状态，不用拔插 USB。

## 主要功能

- **自动还原密钥（Auto Key Recovery）**：按顺序自动串联四步——
  1. `hf 14a info` + `hf mf info` 识别 UID、ATQA/SAK、容量（Mini / 1K / 2K / 4K）、Magic 卡类型和 PRNG 特征；
  2. 把内置密钥库与自定义密钥写成临时字典跑 `hf mf fchk`；
  3. 若全部未命中，先用 NACK 侧信道跑 `hf mf darkside` 拿首个密钥；若有已知密钥且为 `Weak PRNG`，跑 `hf mf nested --blk ...`；若仍有未解开的加固/独立密钥扇区，逐个扇区跑 `hf mf hardnested --blk ... --tblk ...`，并且每解出一个新密钥立刻横向扫一遍剩余未解锁扇区，减少重复采集时间；
  4. 自动读取所有已解锁扇区数据填入下方转储表，解不开的扇区单独标出具体失败原因（如 `Hardnested 超时未恢复`、`Nested 无法找到候选密钥`、`密钥库未匹配`）。
- **MCT 风格连续转储视图（默认）**：打开工作台直接从 `Sector 00` 到末扇区连续排布，不用逐个点扇区切换；每个扇区的尾块（Trailer）用独立底色和左侧色条标出，16 字节按 **Key A（0–5B）｜访问控制位（6–9B）｜Key B（10–15B）** 分色显示，支持单块重读、单块编辑写回（含 Gen1a 后门写块 0）及切换回扇区矩阵概览。
- **转储 / 写入 Dump / 格式化**：支持导出 `.bin` / `.eml`，加载外部 Dump 写回普通卡（跳过块 0）或克隆写回 Magic 卡（含块 0），以及标准数据块清零格式化和 Gen1a `hf mf cwipe` 出厂重置。
- **命令中心 / LF & HF 工作台 / 批处理 / 历史对比**：
  - 命令中心支持中英文搜索高亮、滚动吸顶分类、收藏与最近执行置顶、`↑`/`↓`/`Enter` 键盘导航，点开的命令作为独立标签页并存（支持鼠标中键关标签）。
  - LF 工作台覆盖 EM410x、HID Prox、T55xx、Indala 常用读卡/写入/模拟；HF 工作台覆盖 ISO14443-A/B、NTAG/Ultralight、ISO15693 信息识别与通信测试。
  - 支持多步批处理编排（Pipeline）和两次读卡快照的字节级差异对比（Diff）。

## 已测试环境

| 项目 | 实测值 |
|---|---|
| 操作系统 | Windows 10 / 11 x64 |
| 硬件与接口 | Proxmark3，USB CDC 串口（`COM21`） |
| 固件与客户端 | RRG / Iceman `master/v4.21611-636-gda509461b`（2026 编译版 `proxmark3.exe`） |
| 实测卡片 | Mifare Classic 1K (S50，`ATQA 00 04` / `SAK 08`，混合默认密钥与非默认加密扇区) |
| 构建工具链 | Flutter SDK (Windows Desktop x64) + Visual Studio 2022 C++ Build Tools |

命令行参数按 2026 版 Iceman 客户端适配（如 `hf mf fchk`、`--blk` / `--tblk`）；非常老的旧版客户端如果还用 `-s` / `-t` 或 `*?` 语法，部分自动化按钮的参数会不兼容。

## 依赖要求

1. **直接用发行版**：去 [Releases](https://github.com/lyx7725/ProxStudio/releases) 下载打包好的压缩包即可；若包内未附带客户端，自备一份官方 RRG / Iceman Windows 客户端（含 `proxmark3.exe` 及同目录 DLL / `lualibs` / `dictionaries`）。
2. **从源码构建**：
   - Windows 10 / 11 x64
   - Flutter SDK（已开启 `enable-windows-desktop`）
   - Visual Studio 2022（勾选“使用 C++ 的桌面开发”）

## 构建与运行

```powershell
# 拉取依赖
flutter pub get

# 跑单元与组件测试
flutter test

# 构建 Windows Release 可执行文件
flutter build windows --release
```

构建产物在 `build\windows\x64\runner\Release\pm3_gui.exe`。把你的官方客户端整套文件放进同级的 `pm3_client\` 目录（保证 `pm3_client\proxmark3.exe` 存在），或者启动后进左下角「设置」手动指定 `proxmark3.exe` 的路径即可。

## 使用方法

1. 插上 Proxmark3，左侧边栏「设备连接」会自动扫出 `COM` 口并优先选中 Proxmark3 串口，点「连接」。
2. 把 Mifare Classic 卡片放到天线上，直接点顶部工具栏的「自动还原密钥」；底部终端会自动弹出，显示 PRNG 检测结果、当前选用的还原算法和扇区进度，跑完自动把全部可读块填进下方连续转储表。
3. 需要把整卡存盘点「转储」（可选 `.bin` 或 `.eml`）；需要写卡点「写入 Dump」；需要清空数据块或重置 Gen1a 卡点「格式化」。
4. 想手动指定已知扇区跑 `Nested` / `Hardnested` / `Darkside` 或单独改 Gen1a UID，点工具栏右侧的「手动还原 / Magic 卡」展开抽屉。
5. 想查或跑其他协议命令，点最左侧活动栏顶部的终端图标切到「命令中心」，搜关键字回车打开命令标签页填参数执行。

## 已知限制

- **仅支持 Windows 桌面端**：串口枚举、DWM 深色标题栏同步和 `taskkill /F /T` 进程树清理都是按 Windows 实现的，没有做 macOS / Linux 适配。
- **依赖 2026 版 Iceman 参数规范**：`hf mf nested` / `hf mf hardnested` 使用 `--blk` 和 `--tblk`，在未跟进该参数的旧版客户端上会报 `invalid option`。
- **`Hardnested` 单扇区超时上限设为 10 分钟**：遇到部分非标兼容芯片或天线耦合极差导致长时间采集不到足够随机数时，到 10 分钟会中止该扇区并标记 `Hardnested 超时未恢复`，可在底部终端或手动面板单独重跑。

## 常见问题

**官方 `pm3.bat` 能连上，ProxStudio 点连接超时或找不到字典？**
去「设置」检查指向的是不是完整的客户端目录里的 `proxmark3.exe`（不要只把单个 `.exe` 拷出来丢掉同目录的 `dictionaries/`、`lualibs/` 和依赖 DLL）。另外确认刚才用过的 `pm3.bat` 窗口已经关掉，没有占着同一个 `COM` 口。

**跑 `hf tune`、`lf search` 这类持续监测命令时怎么正常退出？**
命令运行期间底部终端工具条会激活，点「发送回车」即可按官方提示正常退出当前模式；如果命令彻底卡死不响应回车，再点「强制终止」，软件会杀掉进程树并自动重连串口。

**中文显示不好看或想换字体？**
默认采用 `[Segoe UI Variable, Microsoft YaHei UI]` 混排（英文数字走前者、中文走微软雅黑）；进左下角「设置 → 界面字体」可切换为思源黑体（`Noto Sans SC`）或等线（`DengXian`）。

## 许可证

本项目以 **GPL-3.0** 发布，详见 [LICENSE](LICENSE)。工具仅限用于合法授权的硬件安全研究、教学实验与自有卡片备份诊断。
