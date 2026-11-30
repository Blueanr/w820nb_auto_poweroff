# W820NB 智眠管家 (`W820NBPowerOff`)

专为 **iPad Pro 11 寸 (M1, iPadOS 15.0.2)** 与 **TrollStore（巨魔商店）** 打造的漫步者 **Edifier W820NB / W820NB 双金标版** 智能无音频自动关机应用。

> 漫步者 W820NB 在开启主动降噪（ANC）或保持与 iPad 蓝牙连接时，即使停止播放视频/音乐也不会触发自带节能关机，容易导致整夜耗尽电量。本应用在 iPadOS 后台零干扰监测系统音频流，当连续自定义分钟数无任何音频输出时，通过 BLE GATT 自动向耳机下发硬件关机指令（`0xCE`）。

---

## ✨ 核心特性

1. **自定义无音频自动关机时长**
   - 内置 `5 / 10 / 15 / 20 / 30 / 45 / 60 / 90 / 120 分钟` 快捷预设，支持 `1 ~ 180 分钟` 滑块微调，以及精确输入最高 **720 分钟（12 小时）**。
   - 采用单调墙钟时间戳（`Date` 差值）计算剩余秒数，彻底免疫后台定时器合并漂移；倒计时期间一旦恢复任意音频输出，立即满额重置。
2. **零音频污染双源感知（绝不跑静音音频耗电）**
   - 融合 `AVAudioSession.isOtherAudioPlaying`（捕获网页视频、游戏、短视频等混音输出）与私有框架 `MediaRemote.framework`（捕获系统媒体中心播放态与曲目信息）。
   - **不占用音频会话、不播放静音空白音轨**，既不会触发自身误判，也不会让耳机 A2DP 解码器常亮耗电。
3. **专为 iPadOS 15.0.2 (M1 + TrollStore) 定制的后台驻留**
   - 注入 `com.apple.multitasking.unlimitedassertions` 权限，动态调用 `BKSProcessAssertion` 获取系统级无限后台运行断言（完全避开 iOS 15 arm64e 禁用的 PPL 崩溃权限与 `platform-application` Metal 沙盒副作用）。
   - 配合 `CoreBluetooth` `bluetooth-central` 状态恢复、后台自动重连，以及可选的 `3km` 超低功耗定位保活与 **`0xD1 / 0xD2` 耳机芯片硬件定时同步兜底**（即使 iPad 彻底断电或离开蓝牙范围仍可按时关机）。
4. **完整继承 [wh201906/mEDIFIER](https://github.com/wh201906/mEDIFIER) 协议能力**
   - 实时读取并展示耳机 **剩余电量 (`0xD0`)**、**固件版本 (`0xC6`)**、**经典蓝牙 MAC (`0xC8`)**。
   - 支持一键切换 **深度降噪 / 环境通透 / 标准模式 (`0xC1`)** 与 **游戏低延迟模式 (`0x09`)**，内置十六进制协议收发调试终端。
5. **现代双栏工作室级 UI**
   - 原生适配 11 寸 iPad Pro 横竖屏双栏玻璃拟态布局，同时支持分屏浏览（Split View）、侧拉（Slide Over）与 iPhone 单栏自适应布局。

---

## 📦 安装与使用指南（TrollStore）

### 1. 下载 `.tipa` 安装包
- 前往本仓库 [**Releases 页面**](https://github.com/Blueanr/w820nb_auto_poweroff/releases)（或 **Actions** 最新构建产物），在 iPad 上直接下载 **`W820NBPowerOff.tipa`**。
- 下载完成后点击分享 -> 选择 **TrollStore** 打开并安装。

### 2. 首次绑定耳机 BLE 控制通道
1. 先在 iPad **系统设置 -> 蓝牙** 中正常连接 `EDIFIER W820NB` 音频（A2DP）。
2. 打开 **W820NB 智眠**（确保此时手机端未打开官方 *Edifier Connect* App 抢占 BLE 连接）。
3. 点击右上角 **「配对连接」**，应用会自动扫描并连接名为 `EDIFIER BLE`（或 `EDIFIER W820NB`）的低功耗控制服务（UUID `48093801-1a48-11e9-ab14-d663bd873d93` / `48097901-...`）。
4. 首次连接成功后，应用会自动记忆耳机 UUID；此后耳机每次开机连接 iPad 时，后台均会自动静默重连。

---

## 🔌 漫步者协议参考（致谢 `mEDIFIER`）

帧格式：`[0xAA] [LEN] [CMD] [DATA...] [CRC_HI] [CRC_LO]`，其中校验和 `CRC = 0x2019 + sum(前面所有字节)`（大端序 16 位无符号整数）：

| 功能 | 指令字节 | 完整示例帧 (Hex) |
| :--- | :--- | :--- |
| **立即关机** | `CE` | `AA 01 CE 21 92` |
| **查询电量** | `D0` | `AA 01 D0 21 94` |
| **标准 / 降噪 / 环境声** | `C1 01` / `C1 02` / `C1 03` | `AA 02 C1 02 21 88` |
| **游戏模式 开 / 关** | `09 01` / `09 00` | `AA 02 09 01 20 CF` |
| **设置耳机硬件定时 (如 5m)** | `D1 00 05` | `AA 03 D1 00 05 21 9C` |
| **取消耳机硬件定时** | `D2` | `AA 01 D2 21 96` |

---

## 🛠 本地或云端编译

本项目使用 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 管理工程，推送至 GitHub 后由 `.github/workflows/build-tipa.yml` 在 macOS Runner 上自动完成协议校验、无签名编译、`ldid -Sentitlements.plist` 注入签名及 `.tipa` 打包发布。
