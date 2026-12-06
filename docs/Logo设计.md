# HiveCast 几何标识

应用标识保持 `icu.lazyxi.hivecast`。

当前 Logo 按用户指定的几何规则绘制：三个同尺寸正六边形的中心构成等边三角形；薄荷绿三角形连接三个中心，并以背景色隔离线切断与之相交的紫罗兰六边形边线。六边形半径 84 单位，线宽 20；三角形线宽 14，交叉隔离宽度 38；画布 512×512，输出 PNG 为 1024×1024。

- SVG 源图：`assets/brand/hivecast.svg`。
- 应用和托盘 PNG：`assets/brand/hivecast.png`。
- Windows 启动 ICO：`windows/runner/resources/app_icon.ico`，含 16/24/32/48/64/128/256 像素。
- 可复现生成脚本：`scripts/design_logo.ps1`，同时调用 `build_icons.ps1`。

这版使用确定性矢量几何生成，替换之前的 AI 图像方案，使正六边形、中心连线和边线断口保持准确一致。SVG 和 PNG 采用同一组坐标和颜色。
