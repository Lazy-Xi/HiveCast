# HiveCast

Flutter Windows 局域网屏幕共享应用。一个人选择本机网卡 IPv4 地址创建房间，其他人输入该地址加入。**不设置成员人数上限**，实际容量取决于网络带宽、共享路数和设备性能。

应用标识：`icu.lazyxi.hivecast`。几何 Logo 用于应用内品牌、Windows 可执行程序、任务栏和托盘；SVG 源图与几何规范见 [Logo 设计](docs/Logo设计.md)。

## 使用

1. 主机切换到「创建房间」，选择伙伴能够访问的网卡地址，点击创建。
2. 复制顶部主机地址，交给同一局域网的伙伴。其他人填入地址，点击「加入房间」。
3. 创建时可以指定房间名称，默认是「设备名的房间」。设备名称和自定义房间名称会自动保存到应用数据目录，下次启动读取。
4. 每个人默认仅观看。点击「共享我的屏幕」，选择一个完整显示器后开始共享。多个成员可以同时共享，点击画面聚焦，Esc 返回画廊。
5. 点击「停止共享」只停止自己的画面，仍能观看别人。主机主动结束房间会断开所有成员。房主意外掉线时，应用会尝试恢复原连接，再切换到已就绪的备用主机。切换期间画面会暂时中断，后来加入的成员请使用房间底栏的新地址。
6. 点击窗口关闭会隐藏到系统托盘，房间和共享继续。点击托盘图标可恢复；右键选择「退出 HiveCast」才真正退出。

默认端口 `45888`，通常只需填写 IP。高级设置可修改端口，所有设备保持一致。多网卡环境优先选择真实以太网 / Wi-Fi 地址；VPN、虚拟机网卡地址不一定对其他设备可达。

## 开发与构建

当前环境：Flutter 3.50.1 stable / Dart 3.14.0 / Windows x64 / Visual Studio C++ 桌面工具链。

```powershell
flutter pub get
flutter run -d windows
flutter analyze
flutter test
flutter test integration_test/media_test.dart -d windows
flutter test integration_test/window_test.dart -d windows
flutter test integration_test/startup_test.dart -d windows
flutter build windows --release
```

原生集成测试会短暂捕获当前整屏，但媒体仅经本机回环网络传递，不保存画面。需要处于可交互的 Windows 桌面。

可执行程序：`build/windows/x64/runner/Release/hivecast.exe`。分发时必须复制 **整个 Release 目录**（包含 `data` 与 DLL），不能只复制 exe。首次构建会从插件的官方 GitHub release 下载原生 WebRTC 库。

执行 `./scripts/package.ps1` 可顺序检查、构建并同时生成：

- `dist/HiveCast-Windows-x64.exe`：单文件免安装版，复制这个文件即可双击启动。首次启动自动将内置文件释放到 `%LOCALAPPDATA%\HiveCast\portable\<内容哈希>`，以后复用缓存；新版本使用独立缓存目录。启动器使用原生 C++ 和静态运行库，无需 .NET、PowerShell 或解压软件。
- `dist/HiveCast-Windows-x64.zip`：完整目录压缩包，解压后运行 `hivecast.exe`。

已有 Release 构建时，可单独运行 `./scripts/package_portable.ps1` 重新封装单文件。直接执行 `flutter build windows --release` 仍只生成 Flutter 原始目录；完整发布请用 `package.ps1`。打包工具需要 Flutter 使用的 Visual Studio C++ 工具链及 `cmake`。

执行 `./scripts/verify_portable.ps1` 可检查单文件自动解压后的所有文件 SHA256，并确认再次启动复用缓存（会在用户目录留下正常的运行缓存，不打开应用窗口）。

单文件版运行时会写入用户缓存，设置仍保存在原来的应用数据目录。退出后缓存保留，可在所有 HiveCast 进程退出后手动删除 `%LOCALAPPDATA%\HiveCast\portable`。原生集成测试应单独顺序运行，避免同时构建 Windows debug/release 时复用生成目录发生冲突。

## 网络要求

Windows 防火墙需要允许 HiveCast 在专用网络通信：信令使用 TCP 45888（或自定义端口），WebRTC 画面使用动态 UDP。程序不会修改防火墙。若能加入却没有画面，请检查两端的应用防火墙规则、无线 AP 客户端隔离、VPN 路由及 VLAN 策略。

这是可信局域网内的工具。首版没有账号、密码和信令加密，知道地址且网络可达的设备可以加入。WebRTC 媒体使用加密传输；这不等于信令层已有身份认证。

## 已实现

- 网卡地址枚举、创建房间、手动 IP 加入，端口高级设置。
- 主机内置 WebSocket 信令、权威成员列表、晚加入共享同步、断线检测。
- Windows 整屏捕获、多显示器选择、真实缩略图；不采集音频、麦克风和摄像头。
- 多人同时共享、独立停止/重新共享、多屏画廊、聚焦观看。
- 三档捕获画质、成员状态、共享提示、错误反馈和退出确认。
- 深色紫罗兰界面，桌面与窄窗口布局。
- 空白内置标题栏、拖动、边缘缩放、普通窗口圆角、双击最大化/还原、托盘驻留和托盘右键退出。
- 自定义房间名称与设备名称缓存，缓存路径 `%APPDATA%\icu.lazyxi.hivecast\preferences.json`。
- 随包打入 Noto Sans SC 开源字体，统一应用内中英文及数字显示，支持离线运行。

## 结构

```text
lib/core/       协议、IPv4/网卡模型、独立 WebSocket 服务端
lib/session/    房间生命周期、WebRTC 发布/接收与资源清理
lib/ui/         连接页、工作台、屏幕选择器、主题
test/           真实 socket 协议测试及 widget 布局测试
integration_test/  Windows 原生捕获与多路接收测试
docs/方案设计.md   完整产品、交互、架构及验收方案
```

媒体采用发布者到每个观看者的单向 PeerConnection，不依赖云服务、STUN 或 TURN。一个共享者需要发送 N−1 份视频，多人共享时总连接数进一步增加。没有人为人数限制，但不承诺无限容量。暂不支持自动发现、音频、录制或远程控制。

跨物理设备网络、不同 GPU/多屏 DPI、实际帧率和长时间稳定性请按 [验收清单](docs/验收清单.md) 联调。本机多成员测试不能替代这些检查。
