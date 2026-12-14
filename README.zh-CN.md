# MiniDesk

[English](README.md) · **简体中文**

MiniDesk 是一款 macOS 菜单栏工具，让 iPad 用作 Mac 的显示屏。在 Mac 键盘上按 **Control + Option + Command + I**，就能尝试通过随航重新连接附近的 iPad。出门前，打开“外出访问”检查 Mac 是否已准备好接受远程桌面连接。

| 在家使用随航 | 外出前检查 |
| --- | --- |
| ![已记住的 iPad 正在镜像 Mac 桌面](docs/sidecar.zh-CN.png) | ![检查 Tailscale、屏幕共享和睡眠状态](docs/remote.zh-CN.png) |

## 构建与启动

需要一台运行 macOS 14 或更高版本的 Apple 芯片 Mac、一台符合[苹果随航要求](https://support.apple.com/zh-cn/102597)的 iPad，以及 Apple 命令行工具或 Xcode。若尚未安装编译器，先运行 `xcode-select --install`。

```sh
git clone https://github.com/Jemmy-Chen18/MiniDesk.git
cd MiniDesk
./build.command
open build/MiniDesk.app
```

也可以下载源码 ZIP，解压后在该目录运行 `zsh build.command`。脚本会编译 Swift 和 Objective-C、生成应用图标并验证本地临时签名。应用未经 Apple 公证。构建过程无需安装第三方依赖。

MiniDesk 首次运行时会从系统偏好语言中选择支持的语言。点击窗口左下角的 **English** 或 **简体中文** 即可切换。“使用指南”会打开对应语言的离线文档。关闭窗口后，仍可从菜单栏的 iPad 图标打开。

## 在身边连接 iPad

1. 两台设备使用同一 Apple 账户并开启双重认证。有线使用时先解锁 iPad，接入 USB 数据线并点“信任”。无线使用时开启 Wi-Fi、蓝牙和接力。
2. 在“随航显示”中点刷新，选中 iPad，选择“镜像”或“扩展”，点击“连接 iPad”。如果已经连接，选好模式后点“应用布局”。
3. 设备名旁的星号代表已记住。快捷键只连接已记住的设备，未指定设备时需恰好有一台可用。重复按快捷键会保留现有连接。

想在登录时启动，先将应用移至“应用程序”，再开启“登录后打开”。还可以单独开启“启动时尝试连接已记住的 iPad”，应用会在启动后约一分钟内查找设备。

**请保留一台备用显示器。** 随航依赖已登录的 macOS 会话，首次设置、冷启动或 FileVault 解锁时可能需要另一块屏幕。一键连接依赖未公开的 SidecarCore 接口，系统升级后可能失效。此时可在“系统设置 → 显示器 → ＋ → 镜像或扩展到”中选择 iPad。MiniDesk 只在能确定 iPad 身份的双屏环境下调整布局。

## 配置外出访问

macOS 的屏幕共享服务负责传输桌面。MiniDesk 检查本机状态，并可临时阻止 Mac 自动睡眠 2、8、24 或 72 小时。安装、授权和登录由你控制。

1. 两台设备加入同一个可信的 [Tailscale 私网](https://tailscale.com/download)。在 iPad 安装 [Screens 5](https://apps.apple.com/app/id1663047912)，其中含付费项目。
2. 在“系统设置 → 通用 → 共享”中检查[屏幕共享权限](https://support.apple.com/zh-sg/guide/mac-help/mh11848/mac)，只允许自己的 Mac 账户。关闭旧版 VNC 密码选项，不在路由器转发 5900 端口。启用共享后，局域网设备也可能访问该服务。
3. 在“外出访问”中刷新。Tailscale 在线、私网 IPv4 地址有效且本机屏幕共享有响应时，可扫描连接码或把链接粘贴到 [Screens 快速连接](https://help.edovia.com/en/screens-5/features/url-schemes)。如果 iPad 是唯一的显示屏，先记下地址与用户名，断开随航，再选择“Mac 用户”手动连接。
4. 出门前将 iPad 改连手机热点，锁定 Mac 后重新连接并实际操作一次。请保持 Mac 联网和登录。[macOS 图形版 Tailscale 依赖用户登录会话](https://tailscale.com/docs/how-to/run-unattended)，本机检查无法判断外网连接是否成功。

完整步骤、出门前自测清单和排障方法请在本地浏览器打开 [Guide.zh-CN.html](docs/Guide.zh-CN.html)，也可以直接点击应用内的“使用指南”。

## 隐私与维护

- 设备偏好保存在 Mac 本机。二维码在本地生成，连接链接包含用户名、私网 IP 和端口，不含密码。
- MiniDesk 读取 Tailscale 状态、`127.0.0.1:5900` 上的屏幕共享协议响应及节能设置，不运行远程服务器。退出会停止临时保活。要撤销远程访问，请另行关闭系统屏幕共享并检查 Tailscale 设备列表。
- 在已登录图形桌面的 Mac 上运行 `./test.command`。测试使用模拟输入，覆盖设备选择、屏幕识别、睡眠设置、私网状态、链接编码、二维码回读和双语资源。实体设备及外网访问需另行验证。
- 主程序位于 [Sources](Sources)。[Sidecar.m](Sources/Sidecar.m) 在独立进程中调用私有框架。语言文件位于 [Resources](Resources)。提交问题时请附上 macOS 和 iPadOS 版本，并删除设备标识、账户名、地址和二维码。

## 许可证

[MIT](LICENSE) © 2026 Jemmy-Chen18。MiniDesk 是独立开源项目。Apple、Tailscale 和 Screens 的产品各有自己的使用条款。
