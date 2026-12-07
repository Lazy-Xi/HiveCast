# HiveCast 几何标识

两个正六角环以琥珀橙和中性色交扣。以 256 × 256 为画布，每条完整边长为 68，描边宽 15，两环中心垂直距离为 52。圆头与另一环边缘之间留出 7 个单位。

浅色界面使用石墨灰环，深色界面使用银灰环。两版共用从 `#FFD36B` 经 `#FFB62F` 到 `#D87C0C` 的琥珀渐变。系统启动图标与托盘图标使用带深色圆角底板的银灰版本，以适应不同背景。

矢量原稿位于 `assets/brand/hivecast.svg` 和 `assets/brand/hivecast-dark.svg`。修改后在 Windows 运行 `pwsh -File scripts/design_logo.ps1`，脚本会用 Chrome 或 Edge 渲染 PNG，并生成 Windows 多尺寸 ICO 和 Android 各密度启动图标。
