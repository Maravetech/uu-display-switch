# 从超宽桌面到 16:10

## 一个容易误判的地方

便携屏菜单显示 2560×1600，只说明平板输出了这个信号。远端仍可能在传 3440×1440。等比缩到 2560 宽时，画面高度约为 1072，剩下约 528 像素会分到上下两侧。把横向内容放大到填满高度又会裁掉左右。先让 Mac 桌面和远程画面都采用 16:10，再判断码率。

### 缺少远程档

运行 `displayplacer list`，在当前屏幕下找 `res:2560x1600 hz:60`。带 `scaling:on` 的同名项不符合这里的 1× 要求。程序也会跳过标为 Unsafe 的模式。公开版只切换已有模式。

若缺档，可以在有人能就地恢复显示的前提下，参照 [BetterDisplay 系统配置说明](https://betterdisplay.pro/guide/interface-reference/settings/displays/display/system-configuration/) 手动处理。

1. 本地保存系统显示设置、原刷新率和已有型号配置的备份。不要把包含设备标识的输出上传到 issue。
2. 在 BetterDisplay 设置中选实体屏，进入 System Configuration and Flexible Scaling，检查受影响的同型号设备。确认后在自定义缩放分辨率中添加 2560×1600，按提示应用和激活。这可能需要管理员授权、重新连接或重启。若提示许可、机型不支持或没有可恢复途径，请先停止。
3. 查看实际可用模式。目标是逻辑尺寸和像素尺寸均为 2560×1600，且刷新率 60 Hz。确认退出配置工具后仍可用，再返回本地档执行 doctor。不要强行注入时序或覆盖现有文件。

### 连接验证

- 在客户端“显示”里选择原实体屏。单独的虚拟桌面可能只显示壁纸。若屏幕比例正确但界面太小，先调整编辑器字号或浏览器缩放。
- 第一次连接可能先出现超宽画面。等约 15 秒，若 Mac 已切换但客户端仍有黑边，在会话中重选 2560×1600，再检查全屏、裁切和防遮挡。用同一页小字、圆形和窗口四角比对，确认没有拉伸或丢边。
- `uu=1` 表示检测到了该请求，`0` 表示未发现，`-1` 表示无法判断。若与实际会话不符，请停用自动化。可在连接前后本地运行下列命令比对。不要公开完整系统日志。

```sh
pmset -g assertions | grep 'UURemoteServer.*PreventUserIdleDisplaySleep'
```

预期请求名为 `UURemote Disable Display Sleep`，进程路径为 `/Applications/UURemote.app/Contents/Helpers/UURemoteServer`。这是观察到的行为，厂商更新可能改变它。断开信号出现后代理还会等待约 18–21 秒。状态保持期间不会持续抢改手动设置。

### 恢复和移除

在仓库目录运行 `./uu-display restore`。若机器换屏、缺档、出现额外显示器或恢复失败，请核对“系统设置 → 显示器”。只需停用时运行 `./uu-display disable`。两条命令都会先停止代理，移除属于本工具的登录项。命令失败请先确认登录项状态。

- 登录项位于 `~/Library/LaunchAgents/io.github.maravetech.uu-display-switch.plist`。
- 运行文件、指向 displayplacer 的链接、本地配置 profile.plist 和日志位于 `~/Library/Application Support/io.github.maravetech.uu-display-switch/`。
- 确认代理停用后，可在 Finder 中把上面专属的运行目录移到废纸篓，再移走仓库。若换显示器或变更本地刷新率，先停用并将旧运行目录改名留档，再从新屏幕重新检查和启用。
- 手动添加的型号配置与登录项独立。只有确实需要删除自定义分辨率时，才按原备份在原配置工具中撤销对应条目，保留其他设置。
