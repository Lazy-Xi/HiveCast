<p align="center">
  <img src="assets/brand/hivecast.png" alt="HiveCast 图标" width="96">
</p>

# HiveCast

[![支持 Windows、Linux 和 Android](https://img.shields.io/badge/平台-Windows%20%7C%20Linux%20%7C%20Android-985D0B)](#启动应用)
[![Flutter 3.50.1](https://img.shields.io/badge/Flutter-3.50.1-02569B?logo=flutter&logoColor=white)](#从源码构建)
[![WebRTC 点对点传输](https://img.shields.io/badge/WebRTC-点对点传输-287A68?logo=webrtc&logoColor=white)](#画质与网络)

HiveCast 让同一局域网里的多台电脑和 Android 设备同时共享屏幕。一台设备创建房间，其他人输入主机地址即可加入。每个人都可以只看、共享自己的屏幕或应用窗口，或在画廊中点开某一路画面。房间直接运行在创建者的设备上，无需另行部署服务器。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/lobby-dark.png">
  <img src="docs/images/lobby.png" alt="HiveCast 连接大厅，可输入主机地址加入房间，也可切换到创建房间">
</picture>

## 启动应用

每台参与设备都需要运行 HiveCast。按系统选择安装包，本地打包产物位于 `dist/`，文件名中的版本号取自 `pubspec.yaml`。

| 系统 | 文件 | 启动方式 |
| --- | --- | --- |
| Android | `HiveCast-v3.1.0+6-Android.apk` | 将 APK 安装到手机或平板，连接房主所在的局域网。 |
| Windows | `HiveCast-v3.1.0+6-Windows-x64-Setup.exe` | 安装到当前用户目录，创建开始菜单快捷方式，可选桌面快捷方式。 |
| Windows | `HiveCast-v3.1.0+6-Windows-x64-Portable.exe` | 免安装。首次启动会解压内置组件，后续启动复用缓存。 |
| Windows | `HiveCast-v3.1.0+6-Windows-x64.zip` | 完整解压，在解压目录运行 `hivecast.exe`。 |
| Debian / Ubuntu | `HiveCast-v3.1.0+6-Linux-x64.deb` | `sudo apt install ./HiveCast-v3.1.0+6-Linux-x64.deb` |
| Fedora | `HiveCast-v3.1.0+6-Linux-x64.rpm` | `sudo dnf install ./HiveCast-v3.1.0+6-Linux-x64.rpm` |
| Linux 解压版 | `HiveCast-v3.1.0+6-Linux-x64.tar.gz` | 执行 `tar -xzf HiveCast-v3.1.0+6-Linux-x64.tar.gz`，再运行 `./HiveCast-v3.1.0+6-Linux-x64/hivecast`。请保留同目录的 `data` 和 `lib`。 |
| Linux 便携版 | `HiveCast-v3.1.0+6-Linux-x64.run` | 在文件所在目录执行下面两行命令。首次运行会校验并解压应用。 |

```sh
chmod +x HiveCast-v3.1.0+6-Linux-x64.run
./HiveCast-v3.1.0+6-Linux-x64.run
```

Linux x86-64 用户任选一种格式。安装 DEB 或 RPM 后，从应用菜单打开 HiveCast，或执行 `hivecast`。卸载使用 `sudo apt remove hivecast` 或 `sudo dnf remove hivecast`。桌面需要 GTK 3、OpenGL ES、X11 和 PulseAudio 客户端库。使用 Fedora 最小系统时，`libglvnd-gles` 提供所需的 `libGLESv2.so.2`。

## 浏览器加入

原生应用创建房间后，即使还没有人共享，也可以在浏览器打开房间地址，例如 `http://192.168.1.20:45888/`。浏览器会自动跳转到相同 IP 和端口的 HTTPS 地址。首次访问、房主切换或证书更新时，浏览器可能要求重新确认自签名证书。请先向房主核对地址，只在可信网络中加入。如果浏览器策略不允许访问，请使用原生客户端。

填写名称时显示「待加入」，可查看房间名称和已有成员，窄屏下点「成员」查看。页面每 3 秒请求一次只读名单。此时不计入成员，也不接收共享画面。按回车或点击「加入房间」后才建立信令和媒体连接。页面支持画廊、聚焦和停止共享。网页资源随应用提供，无需另开网页服务器。浏览器发起共享时需要手动选择共享源并授权。入房时会检查连接安全性、屏幕采集接口和可读取的页面权限策略，不会主动请求录屏。无法共享时，右上角会显示「仅可观看」，共享和画质选择按钮会停用。

网页和房间预览使用 HTTPS，原生端和浏览器的信令都使用 WSS，旧版明文 WS 客户端需要升级。房主和备用主机各自在内存中为本机共享 IP 生成独立证书，有效期 24 小时，运行 23 小时后尝试更新。退出时释放对应服务和密钥，不写入文件或系统信任库。浏览器保存的信任例外由浏览器管理。原生端首次入房信任该地址首次提供的证书，无法防范首次连接时的冒充。重连和接管时校验通过房间连接获取的证书指纹。

首次访问会根据浏览器类型预填名称，识别失败时使用「浏览器」。成功入房后会记住参与名称。下次打开会预填并选中，可直接修改。网页在确认参与名称前就能从右上角切换主题。原生端和网页端都可以在画廊或聚焦视图右上角打开「设置」，选择浅色、深色或跟随系统。

同一浏览器在同一主机的不同端口间通过 Cookie 共享名称和主题，有效期一年。该主机上的其他服务也可能收到 Cookie，请在可信网络使用。禁用 Cookie 时尝试按站点和端口保存。直接访问其他 IP 无法读取原地址的缓存。

房主意外离线时，已加入的网页先尝试原地址，再跳到已就绪的原生备用主机并校验房间实例。跳转时沿用已确认的名称和主题，屏幕共享需要重新授权。没有备用主机或房主主动结束时，网页提示断开。浏览器不接替房主，旧地址也不会转发新访问。

## 开始共享

1. **创建房间。** 一人选择「创建房间」，选中伙伴能访问的 Wi-Fi 或以太网 IPv4 地址，按需修改房间名称。进入房间后，点击「复制房间地址」，把地址发给伙伴。
2. **加入房间。** 其他人在各自的 HiveCast 中选择「加入房间」，粘贴地址并加入。例如，主机地址为 `192.168.1.20` 时，使用默认端口只需填写这个 IP。
3. **选择共享源。** 加入后默认只观看。点击「共享我的屏幕」，Windows 和 Linux 会在本机加载「整个屏幕」和「应用窗口」的预览。选择显示器或单个窗口，确认后点击「开始共享」。新打开的窗口可通过右上角的刷新按钮加载。Windows 共享单个应用窗口时，最小化会保留最后一帧，还原后自动继续，关闭该窗口会自动结束共享。需要让画面立即消失时，请点击「停止共享」。Android 端按系统提示选择共享内容并授权。多人可以同时共享，点击画面可聚焦观看，桌面按 Esc、Android 按系统返回键回到画廊。
4. **结束共享。** 点击「停止共享」后仍能观看其他人的画面。「离开房间」仅退出自己的设备，房主点击「结束房间」会断开所有成员。

支持系统托盘的桌面可以关闭窗口并继续共享，再从托盘恢复窗口或选择「退出 HiveCast」。点击大厅左下角的设备名称即可修改。旁边的「设置」可切换浅色、深色或跟随系统。应用会记住设备名称、自定义房间名称和主题。

## 画质与网络

HiveCast 通过 WebRTC 将选定的画面直接发送给每位观看者。共享内容仅包含视频。默认「均衡」的目标是 1080p、24 fps。演示文字或静态页面时可以选「流畅」（720p、15 fps），画面变化较多时可以选「清晰」（1080p、30 fps）。

房间没有固定人数上限。每位共享者都要向其他观看者分别发送视频，人数和共享路数增加时，上行带宽与编码负载也会增加。房主意外断线后，应用会尝试重连并切换到已就绪的备用主机。切换成功后，新成员应使用房间中显示的新地址。

| 遇到的问题 | 检查方法 |
| --- | --- |
| 无法加入房间 | 确认主机选择了可达的网卡。防火墙需允许信令连接，默认为 TCP `45888`。自定义端口时可直接粘贴完整的 `IP:端口`。 |
| 能加入，但看不到伙伴的画面 | 检查双方防火墙是否允许 WebRTC 动态 UDP 流量，以及 Wi-Fi 客户端隔离、VPN 或 VLAN 是否限制设备互访。 |
| Linux 上没有显示器可选 | 确认当前会话可以访问正在显示的屏幕。在 X11 图形桌面中重新启动 HiveCast，然后再打开显示器列表。 |

请在可信局域网内使用。知道地址且能连通主机的设备即可加入。当前房间没有密码，WebSocket 信令以明文传输，WebRTC 媒体流使用加密传输。

Android 切换到其他应用后，屏幕共享由前台服务维持。可从系统投屏控件或房间的「停止共享」结束本次录屏。重新开始时会再次请求授权。

## 从源码构建

项目使用 Flutter 3.50.1 和 Dart 3.14.0。Windows 需要 Visual Studio 的 C++ 桌面开发工具链及 CMake。Linux 需要 Clang、CMake、Ninja、pkg-config，以及 GTK 3、Xi、PulseAudio 和 libstdc++ 开发文件。首次构建还会下载 WebRTC 原生库。

在仓库根目录安装依赖并检查项目：

```sh
flutter pub get
dart tool/build_web.dart
flutter analyze
flutter test
```

| 操作 | Windows（PowerShell） | Linux（Bash） |
| --- | --- | --- |
| 启动开发版 | `flutter run -d windows` | `flutter run -d linux` |
| 构建发布文件到 `dist/` | `.\scripts\package.ps1` | `bash scripts/package_linux.sh` |

Android 发布包最低支持 Android 7.0（API 24），目标 SDK 为 36。Gradle 只生成未签名的发布 APK。在 Windows 上配置 Android SDK 和 JDK 17 以上版本，运行 `.\scripts\package_android.ps1`，在本机弹窗输入密钥库密码。脚本默认使用用户目录中的 `hivecast-release.jks`，核对原发布证书指纹并验签后才复制 APK 到 `dist/`。

Windows 打包还需 Inno Setup 7（含简体中文语言文件）。若未安装在默认目录，将环境变量 `ISCC` 指向 `ISCC.exe`。运行 `.\scripts\package.ps1` 生成 Setup、Portable 和 ZIP。

Linux 默认从同一份 Release 构建生成 RUN、TAR.GZ、DEB 和 RPM。打包需要 `dpkg-deb`、`rpmbuild` 和 `desktop-file-validate`，在 Ubuntu 上可执行 `sudo apt install dpkg rpm desktop-file-utils`。只需要便携版时执行 `bash scripts/package_linux.sh --portable-only`。

将同版本 Linux x64 的 `.run`、`.tar.gz`、`.deb`、`.rpm` 放入 `dist/`，运行 `.\scripts\package_android.ps1 -SignLinux` 生成签名 APK、Linux 独立签名和公开证书。最后在 PowerShell 7 中运行 `.\scripts\sign_release.ps1`。脚本下载并校验 Jsign，给 Setup 和 Portable 嵌入 Authenticode 签名和 DigiCert 时间戳，再生成并签署包含所有平台文件的 SHA-256 清单。替换任何发布包后都应重新执行最后一步。

Windows 两个 EXE 的签名者为 `Lazy Xi`。证书为自签名，Windows 默认可能提示不受信任。ZIP 通过签名清单校验。Linux 验签时下载所选文件对应的 `.sig` 和四种格式共用的 `.run.pem`。将下方 `file` 的扩展名改为所选格式。公开证书也可用于验证清单。请通过独立可信渠道核对证书的 SHA-256 指纹，确认两次验签均输出 `Verified OK` 后再核对下载文件。

```bash
cert=HiveCast-v3.1.0+6-Linux-x64.run.pem
file=HiveCast-v3.1.0+6-Linux-x64.run
openssl x509 -in "$cert" -noout -fingerprint -sha256
openssl dgst -sha256 -verify <(openssl x509 -in "$cert" -pubkey -noout) -signature "$file.sig" "$file"
openssl dgst -sha256 -verify <(openssl x509 -in "$cert" -pubkey -noout) -signature SHA256SUMS.txt.sig SHA256SUMS.txt
sha256sum --ignore-missing -c SHA256SUMS.txt
```

发布 GitHub Release 时，标签应指向本次构建的提交。上传清单所列的全部文件和 `SHA256SUMS.txt`、`SHA256SUMS.txt.sig`，并在发布说明中列出实测发行版。密钥库和密码仅保存在本机。

单文件版首次启动使用用户缓存。Windows 位于 `%LOCALAPPDATA%\HiveCast\portable`，Linux 默认为 `~/.cache/icu.lazyxi.hivecast`。Linux 的缓存和设置目录分别遵循 `XDG_CACHE_HOME` 和 `XDG_CONFIG_HOME`。退出所有 HiveCast 进程后可以清理缓存，下次启动会重新解压。

Debian 上已用正式包创建房间并验证 WebSocket 握手。Ubuntu 上的媒体集成测试使用 X11 虚拟显示器，覆盖双向共享、晚加入、停止与重新共享，以及房主掉线后的接替。物理设备互联、多显示器和长时间运行仍需按[验收清单](docs/验收清单.md)验证。房间协议和媒体连接流程见[方案设计](docs/方案设计.md)。
