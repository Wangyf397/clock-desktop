# 副屏时钟（ClockSaver）

macOS / Windows 上的翻页钟屏保：只在指定屏幕上全屏显示，主屏照常使用。

![默认效果](screenshot.png)

## 效果

- 大号数字，每分钟翻页一次（旧数字上半页下翻、新数字下半页翻起）
- 小时和分钟之间是柔和的圆点冒号
- 日期显示在时钟上方
- 可选显示秒：时/分保持大卡片，秒用两张小一号的卡片跟在右侧
- 可选 12/24 小时制，12 小时制会在日期后显示 `AM` / `PM`
- 4 种字体、3 套配色，菜单里切换立刻生效
- 纯黑背景 + 深灰卡片，带折页阴影和中间缝隙

![显示秒 + 午夜蓝](screenshot-seconds.png)

## Windows 版

Windows 免安装包在 [Releases](https://github.com/Wangyf397/clock-desktop/releases/latest) 下载 `ClockDesktop-Windows-x64.zip`，解压后双击 `ClockDesktop.exe`。

![Windows 版](windows/screenshot.png)

- 时钟铺满副屏（没有副屏时用主屏），单击时钟或按 `Esc` 关闭
- 托盘图标在任务栏右下角，右键可设置：显示/隐藏、启动时自动显示、空闲触发、显示屏幕、显示秒、12 小时制、字体、主题、防烧屏漂移、防止屏幕休眠
- 首次运行 SmartScreen 可能提示「未知发布者」，点「更多信息 → 仍要运行」
- 配置保存在 `%APPDATA%\Clock Desktop\settings.json`

Windows 版源码在 [windows/](windows/)，用 Electron 实现，和 macOS 版共用同一套视觉与功能。

## 使用


1. 双击 `build/ClockSaver.app`（放在哪个目录都行，不必放 /Applications）
2. 菜单栏出现一个时钟图标，时钟出现在副屏
3. 点击时钟任意位置或按 `Esc` 关闭显示
4. App 已在后台运行时，再双击 App 或点菜单栏图标，都会重新显示时钟

## 菜单栏选项

| 菜单项 | 说明 |
| --- | --- |
| 显示 / 隐藏时钟 | 手动控制 |
| 启动时自动显示 | 打开 App 时是否直接显示，默认开 |
| 空闲触发 | 无操作 N 分钟后自动出现，一有鼠标/键盘输入就消失；可选 1~30 分钟或关闭 |
| 显示屏幕 | 自动选择副屏，或指定任意一块显示器 |
| 显示秒 | 打开后右侧出现两张小号秒卡片，每秒翻页 |
| 12 小时制 | 勾选后小时按 12 小时显示，日期后带 AM/PM |
| 字体 | 系统黑体 / 圆体 / 等宽 / 衬线 |
| 主题 | 经典黑 / 午夜蓝 / 暖夜 |
| 防烧屏漂移 | 数字缓慢漂移几像素，默认关闭（LCD 不需要，OLED 副屏可开） |
| 显示时防止屏幕休眠 | 显示时钟期间阻止显示器休眠 |
| 退出 | 完全退出 App |

## 安装

```bash
./install.sh
```

会复制到 `/Applications/ClockSaver.app`。

开机自启：系统设置 → 通用 → 登录项 → 添加 `ClockSaver`。

## 从源码构建

需要 macOS 13+ 和 Xcode Command Line Tools。

```bash
./build.sh
```

产物在 `build/ClockSaver.app`，不依赖 Xcode 工程。

## 说明

- App 只覆盖选中的那一块屏幕，不会影响主屏
- 点击时钟即关闭显示（App 仍驻留菜单栏）
- MacBook 的 Liquid Retina 是 LCD，不会永久烧屏；只有 OLED 外接屏才需要考虑漂移
- 本地构建为 ad-hoc 签名；如果首次打开被系统拦下，右键 → 打开

## 卸载

菜单栏图标 → 退出，然后删除 `ClockSaver.app` 和 `~/Library/Preferences/local.clocksaver.plist`。

## 目录结构

```
ClockSaver/
├── Sources/
│   ├── main.swift           # 入口
│   ├── AppDelegate.swift    # 菜单栏、窗口、空闲检测
│   ├── ClockWindow.swift    # 全屏无边框窗口
│   ├── FlipClockView.swift  # 翻页钟渲染与动画
│   ├── Appearance.swift     # 主题与字体
│   └── Settings.swift       # UserDefaults 配置
├── Info.plist
├── build.sh
├── install.sh
└── windows/
    ├── app/                 # Electron 应用（主进程 + 渲染进程）
    ├── tools/make-icons.js  # 图标生成
    └── build-windows.sh     # 打包 Windows 免安装 zip
```
