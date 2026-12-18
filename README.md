# UU Display Switch

让接着 3440×1440 超宽屏的 Mac 在 UU 远程连接期间切换到 **2560×1600 · 60 Hz · 1×**。断开后恢复本地的 60 或 100 Hz。适合用 16:10 平板或便携屏远程办公。

A small macOS LaunchAgent for UU Remote. Switch one ultrawide desktop to 16:10 during a session and restore its saved mode on disconnect. Unofficial, MIT licensed.

## 已测试环境｜Pad + UU 远程 + Mac

实连路径为 **华为 MatePad Pro（MRX-AL09）通过 UU 远程控制 Mac，平板另用 USB-C 接绿联 AP16（CM909）**。便携屏输入为 2560×1600。Mac 端使用 macOS 27.2.1、UU 远程 4.51.0 和 displayplacer 1.4.0。平板端 UU 版本未记录。

| 原型测试设备 | 本地超宽屏 | 观察结果 |
|---|---|---|
| Mac mini M4 | 海信 34G6K，100 Hz | 平板实连，用户确认文字清晰。修正异常回切后，已验证空闲恢复，完整实断仍待复测 |
| 另一台 M4 Mac | 海信 34G6K，60 Hz | 实连后 Mac 编码为 HEVC 2560×1600，断开恢复 3440×1440 |
| M2 Mac | WCAN，60 Hz | 实连后 Mac 编码为 HEVC 2560×1600，断开恢复 3440×1440 |

以上为**原型实连**。仓库公开版已通过编译、只读探测及模拟测试，未在独立新机上做完整实连。编码器记录无法证明平板实际解码帧率或色度采样格式。

## 先手动验证一次

1. 先在 Mac 旁操作。确认只接一块外接主屏，无镜像、旋转、虚拟扩展屏或内建屏。保留能在本地恢复画面的方式。切换会改变实体屏桌面，可能短暂闪烁、重排窗口或在超宽屏两侧留边。
2. 打开 UU，选原来放着应用的实体屏。在客户端试 **2560×1600、60 帧、原画 30M**。检查文字和四角。若手动就不清楚，先看[诊断步骤](GUIDE.md)。
3. 断开 UU，手动把 Mac 调回平常用的 **3440×1440、1×、60 或 100 Hz**。本工具只接受这两种本地档，且要求远程档已存在。请勿同时启用别的分辨率自动化。

## 安装与使用

需要 macOS 图形登录会话、Xcode Command Line Tools、Homebrew、[displayplacer](https://github.com/jakehilborn/displayplacer) 和装在系统“应用程序”目录的 UU 远程。若缺少开发工具，可先运行 `xcode-select --install`。程序不请求管理员权限，不写显示器覆盖文件。

```sh
brew install displayplacer
git clone https://github.com/Maravetech/uu-display-switch.git
cd uu-display-switch
./uu-display doctor
```

当出现 `Screen and modes ready`，再执行下面两行。首次启用会在本机记录屏幕身份和当前本地刷新率，并注册当前用户的登录代理。

```sh
./uu-display enable
./uu-display status
```

从平板连接，约 15 秒后检查。断开约 25 秒后复查。请分别在两种状态下运行 `./uu-display status`。

| 时机 | 预期读数 |
|---|---|
| 连接后 | `logical=2560x1600 pixels=2560x1600 hz=60.00`，`uu=1` |
| 断开后 | `logical=3440x1440 pixels=3440x1440`，刷新率回到保存值，`uu=0` |

**停用并恢复本地档**可运行 `./uu-display restore`。只停用并保留当前画面用 `./uu-display disable`。若当前为未知模式，恢复命令会停用代理并拒绝切换。请在 macOS“系统设置 → 显示器”手动选回原档。详见[验证、排障与移除](GUIDE.md)。

## 原理和边界

- 每 3 秒通过 IOKit 检查 UU 服务的显示防休眠请求，连续两次有效才进入远程档，连续七次消失才恢复。信号未知时清空连续计数。任意 UU 客户端都可能触发，换版本需重新验证。程序不捕获画面，不读取 UU 账号，不发送网络请求。
- 代理仅在已登录的图形会话中运行。它不会防止 Mac 睡眠，不支持无头、多屏、镜像或依赖 HiDPI 的桌面。实体屏的面板像素不变。它不控制平板码率、实际视频尺寸和显示器输出。
- 切换前按本机显示器身份和模式列表检查。稳定连接或实际断开时允许纠正 UU 留下的第三种模式。空闲启动遇到第三种模式会跳过。写入约两秒后复查，失败且同屏模式确实改变时尝试一次恢复。无法保证拔线或驱动故障后的自动恢复。
- 公开版在目标机采集屏幕身份，独立安装。回退使用本次切换前保留的 CoreGraphics 模式对象，避免跨会话复用模式编号。

## 开发者检查

```sh
./uu-display test
/usr/bin/python3 -m unittest discover -s tests -v
```

第一项检查模式过滤、单屏解析、会话抖动与第三档保护。第二项使用临时文件和模拟的 launchctl 检查本地档识别、异常拒绝和启停顺序。两项均不切换显示模式。

本项目独立开发，与 UU、Apple、BetterDisplay 和显示器厂商无隶属关系。[MIT](LICENSE) 仅用于本仓库代码与文档，第三方软件按各自许可使用。
