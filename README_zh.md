<p align="center">
  <img src="assets/AppIcon.png" width="96" height="96" alt="PicPicker App Icon" />
</p>

<h1 align="center">PicPicker</h1>

<p align="center">
  <strong>专为 macOS 打造的极速、轻量级 Lightroom 风格选片工具——告别臃肿，专注选片。</strong>
</p>

<p align="center">
  <a href="https://www.apple.com/macos/"><img src="https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white" alt="macOS 14+" /></a>
  <a href="https://swift.org/"><img src="https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white" alt="Swift 6" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License: MIT" /></a>
</p>

<p align="center">
  <a href="README.md">English</a> | 简体中文
</p>

---

## 为什么选择 PicPicker？

每次旅行或拍摄归来，面对成百上千张照片，仅仅为了筛掉废片、对比连拍、挑出精选而启动庞大的修图软件，往往既耗时又吃内存。

**PicPicker** 是一款基于 SwiftUI、AppKit 与 ImageIO 开发的原生 macOS 应用，专注于**键盘驱动的高速选片体验**与**极致低内存占用**。直接打开任意照片文件夹，通过多轮筛选快速完成剔除、评级、打标，并安全地将废片批量移至系统废纸篓。

---

## 核心特性

- **批量标记废片与安全移至废纸篓** — 按 `X` 快速标记废片，一键筛选复查，确认后批量移至 macOS 废纸篓（随时可恢复，绝不直接永久删除）。
- **1–5 星评级与多轮晋级筛选** — 按 `1`–`5` 打星（再次按下同一数字键或按 `0` 可清除星级）。配合 `≥1★`、`≥3★` 等筛选条件，轻松实现多轮递进选片。
- **场景与人物标签 + 自定义单键快捷键** — 支持将照片按**场景（Scene）**与**人物（People）**分类，可为常用标签绑定单键快捷键实现一键打标，并支持多标签 **AND / OR** 组合筛选。
- **网格 / 放大 / 对比三视图** — 在缩略图**网格视图（`G`）**、全屏**放大视图（`E`）**以及双图并排**对比视图（`C`）**之间无缝切换，连拍挑锐度一目了然。
- **超低内存 ImageIO 图像管线** — 使用 `CGImageSourceCreateThumbnailAtIndex` 直接从磁盘按需降采样，避免将 4000 万像素原图整张解码进内存；结合有界字节容量的 `NSCache`、并发解码信号量、`DispatchSource` 系统内存压力自动清理、EXIF 懒加载以及实时 `phys_footprint` 内存监控。
- **无损 Sidecar 目录文件** — 所有星级、旗标、标签与自定义快捷键均保存在照片文件夹内的 `.picpicker.json` 文件中，不修改原图，不依赖中心数据库，随文件夹迁移。
- **RAW + JPEG 智能合并** — 自动将同目录下同名 RAW 与 JPEG 合并为一项展示，星级、标签与移至废纸篓操作自动成对同步生效。
- **一键导出筛选结果** — 将当前筛选出的精选照片批量复制或移动到目标文件夹，支持选择**全部（RAW + JPEG）**、**仅 JPEG / 普通格式**或**仅 RAW**，并可按星级自动归类到子文件夹。
- **浅色 / 深色 / 跟随系统主题** — 在设置中一键切换外观主题，适配不同修图与选片环境。
- **中英双语界面（English / 简体中文）** — 原生双语支持，随时切换。

---

## 快速开始

### 环境要求

- **macOS 14.0 (Sonoma)** 或更高版本
- **Swift 6.0+**（Xcode 16+ 或 macOS Command Line Tools）

### 从源码直接运行

```bash
git clone https://github.com/cookielau/PicPicker.git
cd PicPicker
swift run
```

### 打包为独立的 `.app` 应用

```bash
./scripts/build_app.sh
open dist/PicPicker.app
```

如需全局安装，将 `dist/PicPicker.app` 拖入 `/Applications/` 即可。

### 运行单元测试

```bash
swift test
```

---

## 键盘快捷键速查

| 分类 | 快捷键 | 功能 |
| :--- | :--- | :--- |
| **导航** | `←` / `→` / `↑` / `↓` | 移动选中照片 |
| **视图切换** | `G` | 网格视图（Grid） |
| | `E` | 单图放大视图（Loupe） |
| | `C` | 双图对比视图（Compare） |
| **星级评级** | `1` – `5` | 设置 1–5 星（重复按键清除星级） |
| | `0` | 清除星级 |
| **旗标** | `P` | 标记为入选（Picked） |
| | `X` | 标记为废片（Rejected） |
| | `U` | 清除旗标（Unflag） |
| **标签打标** | 自定义单键（如 `A`、`S`、`D` 等） | 切换对应场景 / 人物标签 |
| **缩放预览** | `Z` / `Space` | 切换 100% 缩放 / 快速预览 |
| **工具** | `I` | 显示/隐藏 EXIF 与信息面板 |
| | `⌘O` | 打开照片文件夹 |
| | `⌘⌫` | 将所有废片批量移至 macOS 废纸篓 |

> 完整的 3 轮旅行选片工作流与快捷键自定义教程，请参阅[用户手册](docs/USER_MANUAL.md)。

---

## 项目架构

PicPicker 采用清晰的双 Target Swift Package 结构：

```text
PicPicker
├── Sources/
│   ├── PicPickerCore/        # 数据模型、状态管理、ImageIO 图像管线、Sidecar 持久化、本地化
│   └── PicPickerApp/         # SwiftUI 界面、AppKit 键盘事件监听、macOS 窗口交互
├── Tests/
│   └── PicPickerCoreTests/   # 模型、筛选、标签、目录持久化与内存逻辑单元测试
├── scripts/
│   └── build_app.sh          # Release 版 .app 打包脚本
└── docs/
    ├── ARCHITECTURE.md       # ImageIO 内存管线、Sidecar 格式与键盘事件架构详解
    └── USER_MANUAL.md        # 3 轮选片工作流与高级功能使用指南
```

更多底层技术细节请参阅 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

---

## 参与贡献

欢迎提交 Issue 和 Pull Request！请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md) 了解开发环境配置、提交规范、测试要求与本地化指南。

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。Copyright (c) 2026 CookieLau & PicPicker Contributors.
