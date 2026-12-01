# Photoshop 离线启动 · macOS 版 Codex 技能

想在 Mac 上离线修图，又习惯从 Finder 双击打开文件？这个 Codex 技能会为你已安装的 Photoshop 生成一个「离线启动」图标。把 PSD、PSB 关联到它以后，双击文件即可进入受限的 Photoshop 会话。启动器送达文件后自动退出，无需常驻第三方防火墙。

**生效范围取决于打开方式。** 直接点击 Adobe 原版图标仍按原方式启动。只想偶尔离线使用时，可以保留现有文件关联，按需点击离线图标。

## 安装到 Codex

把这句话发给 Codex：

> 请从 GitHub 仓库 `chenyongzhuo66-dot/photoshop-offline-macos` 安装技能，技能目录是 `skills/photoshop-offline-macos`。

安装后，在新的 Codex 对话中输入：

> 用 $photoshop-offline-macos 为我的 Photoshop 创建离线启动器，并让 PSD、PSB 默认用它打开。

需要 Mac、本机已安装的正式版 Adobe Photoshop、Python 3、Xcode 命令行工具，以及系统提供的 `sandbox-exec`。启动器在本机构建，默认存放在用户的「应用程序」目录。自定义输出目录时，请选择本机未同步的文件夹；iCloud 等服务添加的文件属性可能导致 macOS 签名验证失败。若安装了多个 PS 版本，可在请求中指定年份或应用路径。

[查看技能指令和源码](skills/photoshop-offline-macos/)

## 日常怎么用

| 操作 | 结果 |
| --- | --- |
| 打开「Photoshop 离线启动」 | 启动指定版本的 PS，沙盒限制本次运行 |
| 在 Finder 双击 PSD、PSB | 配置默认关联后，自动启动离线 PS，或把文件交给已打开的离线会话 |
| 普通版 PS 已在运行，再双击文件 | 启动器提示先保存并退出，随后可重新双击 |
| 从原版 PS 图标打开 | 走 Photoshop 原有的启动方式，离线限制不会生效 |

首次启动时，macOS 可能询问是否允许访问“文稿”文件夹。根据自己的文件位置选择即可。设置默认应用时，系统也可能分别弹出 PSD 和 PSB 的确认框。

## 限制范围

启动器通过 macOS 沙盒限制 Photoshop 进程及继承沙盒的子进程直接联网，阻止其向系统定位服务查询位置，并限制通过 Launch Services 打开其他程序。它不改变系统定位开关。照片本身的 EXIF/GPS 信息仍可能被 Photoshop 读取；独立运行的 Creative Cloud 等进程也有自己的权限。

云文档、在线素材、生成式功能以及依赖联网的插件可能无法使用。使用前可在自己的版本上打开本地文件副本，确认需要的编辑功能可用。原型测试环境为 Apple Silicon、macOS 27.0.1 和 Photoshop 2024；其他系统与 PS 版本需在本机验证。Photoshop 移到新路径后需重新生成启动器。

## 手动构建

在仓库根目录执行以下命令。示例中 Photoshop 的路径需要换成本机实际路径。

```sh
cd skills/photoshop-offline-macos
python3 scripts/build.py --photoshop "/Applications/Adobe Photoshop 2024/Adobe Photoshop 2024.app"
open "$HOME/Applications/Photoshop 离线启动.app"
```

如需双击关联，先记下当前默认应用，再设置离线启动器：

```sh
swift scripts/associations.swift status
swift scripts/associations.swift set "$HOME/Applications/Photoshop 离线启动.app"
```

## 恢复默认打开方式

在 Finder 中选中一个 PSD，按 ⌘I，在「打开方式」选择之前的应用并点「全部更改」。对 PSB 再做一次，然后将「Photoshop 离线启动」移入废纸篓即可。原版 Photoshop 可以继续使用。
