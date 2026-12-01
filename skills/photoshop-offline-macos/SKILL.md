---
name: photoshop-offline-macos
description: 在 Mac 上为已安装的 Adobe Photoshop 制作离线启动器，限制本次运行的网络和系统定位访问。适合希望无需常驻第三方防火墙，或想让 Finder 双击 PSD、PSB 直接离线打开的用户。
---

# Photoshop 离线启动

先确认用户接受按启动入口限制。用户要从任意入口强制断网时，应说明直接打开 Adobe 原应用会绕过本方案。已获得安装或关联授权时直接执行对应步骤。

1. 在本机查找正式版 Photoshop，读取应用包的 Info.plist，核对标识为 com.adobe.Photoshop。若有多个版本且用户未指定，先让用户选择。检查 macOS、Python 3、Xcode 命令行工具和 sandbox-exec 是否可用。
2. 在本技能目录执行 `python3 scripts/build.py --photoshop "/实际路径/Adobe Photoshop.app"`。默认输出到当前用户的 Applications 目录。若同名启动器已存在，先核对版本和目标程序；更新时保留旧启动器以便回退。
3. 用户要求双击离线打开时，先运行 `swift scripts/associations.swift status` 记录两种格式原有的默认应用，再运行 `swift scripts/associations.swift set "$HOME/Applications/Photoshop 离线启动.app"`。macOS 可能要求用户在桌面确认。查看脚本读回的两条路径；部分成功时只报告已生效的格式。
4. 用临时副本验证。分别验证关闭 PS 时双击、PS 离线运行时再次双击。现有会话包含用户工作时，保留会话并说明哪种情况尚未实测。检查窗口里是否出现文档，并区分“文件已投递”和“编辑器已显示文档”。启动器会拒绝把文件交给普通 PS 进程。遇到这种提示，请用户保存后正常退出 PS。
5. 检查网络行为可在同一配置下运行 `sandbox-exec -f assets/offline.sb /usr/bin/nc -zw1 127.0.0.1 9`，应看到权限拒绝。连接被拒绝、超时或没有活动套接字，都不足以证明沙盒规则生效。定位验证可对沙盒内进程检查 locationd 的 Mach 服务查找是否返回权限拒绝。

恢复时，优先按记录分别恢复 PSD 和 PSB 的关联。原来都指向同一应用时可用 associations.swift 的 set 命令。两者原来不同时，用 Finder「显示简介 → 打开方式 → 全部更改」分别恢复，然后将启动器移入废纸篓。
