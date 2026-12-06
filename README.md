<p align="center">
  <img src="assets/brand/hivecast.png" alt="HiveCast 图标" width="96">
</p>

# HiveCast

HiveCast 让同一局域网里的多台电脑同时共享屏幕。一台电脑创建房间，其他人输入主机地址即可加入。每个人都可以只看、共享自己的显示器，或在画廊中点开某一路画面。房间直接运行在创建者的电脑上，无需另行部署服务器。

![HiveCast 连接大厅，可输入主机地址加入房间，也可切换到创建房间](docs/images/lobby.png)

## 启动应用

每台参与的电脑都需要运行 HiveCast。按系统选择对应的 x64 文件，本地打包产物位于 `dist/`。

| 系统 | 文件 | 启动方式 |
| --- | --- | --- |
| Windows | `HiveCast-Windows-x64.exe` | 双击运行。首次启动会解压内置组件，后续启动复用缓存。 |
| Windows | `HiveCast-Windows-x64.zip` | 完整解压，在解压目录运行 `hivecast.exe`。 |
| Linux 桌面 | `HiveCast-Linux-x64.run` | 在文件所在目录执行下面两行命令。首次运行会校验并解压应用。 |

```sh
chmod +x HiveCast-Linux-x64.run
./HiveCast-Linux-x64.run
```

同一份 Linux 单文件已在 Ubuntu 22.04.5、Debian 13 和 Fedora 44 的 x86-64 虚拟 X11 桌面启动验证。桌面需要 GTK 3、OpenGL ES、X11 和 PulseAudio 客户端库。使用 Fedora 最小系统时，`libglvnd-gles` 提供所需的 `libGLESv2.so.2`。

## 开始共享

1. **创建房间。** 一人选择「创建房间」，选中伙伴能访问的 Wi-Fi 或以太网 IPv4 地址，按需修改房间名称。进入房间后，点击「复制房间地址」，把地址发给伙伴。
2. **加入房间。** 其他人在各自的 HiveCast 中选择「加入房间」，粘贴地址并加入。例如，主机地址为 `192.168.1.20` 时，使用默认端口只需填写这个 IP。
3. **选择显示器。** 加入后默认只观看。点击「共享我的屏幕」，从预览中选择一块显示器。多人可以同时共享，点击画面可聚焦观看，按 Esc 返回画廊。
4. **结束共享。** 点击「停止共享」后仍能观看其他人的画面。「离开房间」仅退出自己的设备，房主点击「结束房间」会断开所有成员。

支持系统托盘的桌面可以关闭窗口并继续共享，再从托盘恢复窗口或选择「退出 HiveCast」。设备名称可在大厅右上角修改，应用会记住设备名称与自定义房间名称。

## 画质与网络

HiveCast 通过 WebRTC 将显示器画面直接发送给每位观看者。共享内容仅包含视频。默认「均衡」的目标是 1080p、24 fps。演示文字或静态页面时可以选「流畅」（720p、15 fps），画面变化较多时可以选「清晰」（1080p、30 fps）。

房间没有固定人数上限。每位共享者都要向其他观看者分别发送视频，人数和共享路数增加时，上行带宽与编码负载也会增加。房主意外断线后，应用会尝试重连并切换到已就绪的备用主机。切换成功后，新成员应使用房间中显示的新地址。

| 遇到的问题 | 检查方法 |
| --- | --- |
| 无法加入房间 | 确认主机选择了可达的网卡。防火墙需允许信令连接，默认为 TCP `45888`。自定义端口时可直接粘贴完整的 `IP:端口`。 |
| 能加入，但看不到伙伴的画面 | 检查双方防火墙是否允许 WebRTC 动态 UDP 流量，以及 Wi-Fi 客户端隔离、VPN 或 VLAN 是否限制设备互访。 |
| Linux 上没有显示器可选 | 确认当前会话可以访问正在显示的屏幕。在 X11 图形桌面中重新启动 HiveCast，然后再打开显示器列表。 |

请在可信局域网内使用。知道地址且能连通主机的设备即可加入。当前房间没有密码，WebSocket 信令以明文传输，WebRTC 媒体流使用加密传输。

## 从源码构建

项目使用 Flutter 3.50.1 和 Dart 3.14.0。Windows 需要 Visual Studio 的 C++ 桌面开发工具链及 CMake。Linux 需要 Clang、CMake、Ninja、pkg-config，以及 GTK 3、Xi、PulseAudio 和 libstdc++ 开发文件。首次构建还会下载 WebRTC 原生库。

在仓库根目录安装依赖并检查项目：

```sh
flutter pub get
flutter analyze
flutter test
```

| 操作 | Windows（PowerShell） | Linux（Bash） |
| --- | --- | --- |
| 启动开发版 | `flutter run -d windows` | `flutter run -d linux` |
| 构建发布文件到 `dist/` | `.\scripts\package.ps1` | `bash scripts/package_linux.sh` |

推送后发布 GitHub Release 时，标签应指向本次构建的提交。将 Windows 单文件、Windows ZIP 和已验证的 Linux 单文件作为附件，并在发布说明中列出实测发行版。

单文件版首次启动使用用户缓存。Windows 位于 `%LOCALAPPDATA%\HiveCast\portable`，Linux 默认为 `~/.cache/icu.lazyxi.hivecast`。Linux 的缓存和设置目录分别遵循 `XDG_CACHE_HOME` 和 `XDG_CONFIG_HOME`。退出所有 HiveCast 进程后可以清理缓存，下次启动会重新解压。

Debian 上已用正式包创建房间并验证 WebSocket 握手。Ubuntu 上的媒体集成测试使用 X11 虚拟显示器，覆盖双向共享、晚加入、停止与重新共享，以及房主掉线后的接替。物理设备互联、多显示器和长时间运行仍需按[验收清单](docs/验收清单.md)验证。房间协议和媒体连接流程见[方案设计](docs/方案设计.md)。
