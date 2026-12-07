# ProxStudio

**A modern Windows desktop workstation for Proxmark3 (RRG / Iceman).**

English | [简体中文](README.zh-CN.md)

---

## Overview

**ProxStudio** is a Flutter-based Windows GUI built around the official **Proxmark3 (RRG / Iceman)** client (`proxmark3.exe`). Instead of re-implementing USB CDC framing or maintaining a fragile fork of device protocols, ProxStudio manages an interactive, persistent `proxmark3.exe` subprocess over `stdin`/`stdout` with sentinel-based command framing and real-time stream parsing.

This design keeps full compatibility with upstream Iceman firmware and client updates while delivering an IDE-style multi-tab workspace tailored for RFID/NFC analysis, Mifare Classic key recovery, and continuous hex dump editing.

> [!NOTE]
> Precompiled binaries and bundled `pm3_client` runtimes are **not** stored in the source repository. End-user builds are distributed via **GitHub Releases**.

---

## Architecture

```text
+-------------------------------------------------------------------------+
|                           ProxStudio (Flutter)                          |
|  Activity Bar  |  Resizable Side Panel  |  Multi-Tab Workspace (Mifare, |
|                |  (Command Tree / Port) |  LF, HF, Pipeline, Diff, ...) |
|  Bottom Interactive Terminal (stdin + <Enter> + Process-Tree Guard)     |
+------------------------------------+------------------------------------+
                                     | ChangeNotifier (Pm3Provider)
                                     v
+-------------------------------------------------------------------------+
|                        Service & Parsing Layer                          |
|  - Pm3ProcessService : Persistent proxmark3.exe pipe & sentinel framing |
|  - Pm3OutputParser   : ANSI strip, 2026 fchk/nested/darkside/dump parse |
|  - Pm3CommandRegistry: Runtime `--fulltext` parser (900+ CLI commands)  |
|  - KeyStoreService / DumpFileService / ReportService (.bin/.eml/.html)  |
+------------------------------------+------------------------------------+
                                     | Local Subprocess (COMx)
                                     v
                        proxmark3.exe  <--->  Proxmark3 Hardware
```

### Design Highlights

- **Upstream CLI Parity**: Spawns `proxmark3.exe` with the client directory as `workingDirectory` and `HOME` configured to match `pm3.bat`, ensuring relative resource files, Lua scripts, and dictionaries resolve identically to the official terminal.
- **2026 Iceman Client Support**: Adapts to modern flag and table formats (`hf mf fchk`, `hf mf nested --blk ...`, `hf mf hardnested --blk ... --tblk ...`, `hf mf darkside`).
- **Process-Tree Recovery**: On Windows, interrupting wedged commands uses `taskkill /F /T /PID` followed by automatic serial reconnection so the session recovers cleanly without unplugging hardware.
- **Restrained Studio Palette**: Dark-first surface hierarchy inspired by professional creative/IDE tools, avoiding harsh saturated colors while keeping clear semantic indicators.

---

## Key Capabilities

| Module | Capabilities |
| :--- | :--- |
| **Mifare Classic Workbench** | Card identification (`UID` / `ATQA` / `SAK` / `PRNG` / Magic detection), automated multi-stage key recovery (`Auto Key Recovery`), MCT-style continuous dump viewer with color-coded sector trailers, `.bin` / `.eml` dump export & card write-back, standard & Gen1a formatting. |
| **Command Center** | Dynamically indexes 900+ commands from `proxmark3.exe --fulltext`, generates typed parameter forms, highlights search matches, pins favorites/recent commands, and supports keyboard navigation. |
| **LF & HF Workbenches** | Quick workflows for EM410x, HID Prox, T55xx, Indala, ISO14443-A/B, NTAG/Ultralight, and ISO15693. |
| **Pipeline & Diff** | Drag-and-drop multi-step task sequencing and byte-level dump snapshot comparison. |
| **Interactive Terminal** | Auto-expands during operations to surface strategy diagnostics, live command logs, raw `stdin` input, `<Enter>` exit for continuous modes (`hf tune`, `lf search`), and forced termination. |

For detailed Chinese operation guides, automated key recovery stages, and Windows troubleshooting, see [README.zh-CN.md](README.zh-CN.md).

---

## Building from Source

### Prerequisites

- **OS**: Windows 10 / 11 (x64)
- **Toolchain**: Flutter SDK (with Windows desktop support) & Visual Studio 2022 (`Desktop development with C++`)
- **Proxmark3 Client**: Official Windows `proxmark3.exe` build (RRG / Iceman)

### Build Steps

```powershell
# 1. Clone the repository
git clone https://github.com/lyx7725/ProxStudio.git
cd ProxStudio

# 2. Fetch Dart/Flutter dependencies
flutter pub get

# 3. Run unit & widget tests
flutter test

# 4. Build Windows Release executable
flutter build windows --release
```

After building, place your official client files under `build\windows\x64\runner\Release\pm3_client\` (or `pm3_client\` in the project root during development), or select `proxmark3.exe` manually in **Settings**.

---

## License & Disclaimer

- Licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE).
- **Responsible Use**: ProxStudio is intended solely for authorized security research, hardware testing, education, and personal card backup/diagnostics. Ensure you have explicit authorization before analyzing or modifying any RFID/NFC media.
