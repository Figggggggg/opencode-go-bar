# OpenCode Go Bar

一个常驻 macOS 菜单栏的小工具，用来查看 **OpenCode Go** 订阅的 5 小时、每周、每月额度。

M1 版本：能读取真实数据、自动刷新、断网显示缓存，并提供菜单栏设置。

![菜单栏弹窗](preview/popover-light.png)

## 功能

- 菜单栏显示 5 小时窗口剩余百分比，前面带一个按额度变色的圆环
- 点击弹窗查看三个窗口：
  - 剩余百分比与进度条
  - 已用 / 总额（Console 数据源可用时）
  - 距离重置的倒计时 / 重置日期
  - 下次续费日期与金额
- 自动刷新：默认 5 分钟，可调 1–30 分钟；点击弹窗和系统唤醒时也会刷新
- 断网或接口异常时显示上次成功数据，并标注“缓存”
- 设置：菜单栏显示哪个窗口、刷新间隔、登录时自动启动
- 只读本机 opencode 凭据，不修改 opencode 的任何数据

## 系统要求

- macOS 13 或更高
- Apple Silicon（M1/M2/M3/M4…）
- 本机已安装并登录 opencode：
  ```bash
  opencode auth login opencode
  ```

## 安装

1. 从 [Releases](https://github.com/Figggggggg/opencode-go-bar/releases/latest) 下载 `OpenCodeGoBar-0.1.0.zip`，或按下方“从源码构建”自行打包
2. 解压后把 `OpenCodeGoBar.app` 拖到 `/Applications`
3. 首次打开时，如果系统提示“无法验证开发者”，右键点击 App → **打开**，再确认一次
   - 如果仍被拦截，可在终端执行：
     ```bash
     xattr -dr com.apple.quarantine /Applications/OpenCodeGoBar.app
     open /Applications/OpenCodeGoBar.app
     ```
4. 菜单栏右上角会出现类似 `◔ 5h 92%` 的图标，点击即可展开

App 是本地临时签名（ad-hoc），没有 Apple Developer ID 公证；这是本机自用版本的预期行为。

## 数据来源

按优先级自动回退：

1. **OpenCode Console**：`GET https://opencode.ai/console/api/go/status`
   - 数据最全：精确金额、三个窗口、续费日
   - 读取 opencode 的 Console 登录 token
2. **Go API Key**：`GET https://opencode.ai/zen/go/v1/usage`
   - 只返回百分比和重置时间
   - 从 `opencode.db` 的 `credential` 表读取，或环境变量 `OPENCODE_GO_API_KEY`
3. **本地缓存**：`~/Library/Application Support/OpenCodeGoBar/snapshot.json`
   - 网络失败或首次启动尚未完成时显示

Console token 过期时会自动回退到 API Key，不需要手动处理。两者都失效时，重新执行：

```bash
opencode auth login opencode
```

## 隐私

- 只读取本机 `~/.local/share/opencode/opencode.db` 中的凭据，只读打开
- Key / token 只在内存中使用，不写日志、不写入缓存、不上传
- 只向 `opencode.ai` 发起用量查询
- 没有遥测、没有第三方统计

## 从源码构建

```bash
cd opencode-go-bar
./scripts/test.sh          # 63 项本地检查
./scripts/build.sh         # 生成 dist/OpenCodeGoBar.app 和 zip
```

构建只依赖 Command Line Tools 自带的 Swift，不需要完整 Xcode。

也可以直接：

```bash
swift build -c release
swift run OpenCodeGoBar
```

## 自检

项目自带一个不依赖 XCTest 的检查程序（Command Line Tools 不带 XCTest）：

```bash
./scripts/test.sh          # 离线解析、凭据、缓存、格式化
./scripts/test.sh --live   # 额外请求一次真实接口
```

## 故障排查

| 现象 | 处理 |
|---|---|
| 菜单栏显示 `5h --` | 没有读到数据，点开弹窗看错误提示 |
| `没有找到本机 opencode 凭据` | 运行 `opencode auth login opencode` |
| `Console 登录已过期` 且 API Key 也失败 | 重新登录 opencode |
| 弹窗显示“缓存” | 当前网络/接口失败，显示的是上次成功数据 |
| 登录时自动启动失败 | 未公证的 App 可能需要在「系统设置 › 通用 › 登录项」中手动允许；建议把 App 放在 `/Applications` |
| 想看详细日志 | `~/Library/Logs/OpenCodeGoBar.log`，或设置页点“打开日志” |

## 已知限制（M1）

- 未做 Apple 公证，首次打开需要右键确认
- 只构建了 Apple Silicon 版本
- 使用的是 opencode 的非官方接口，接口变更时可能需要更新
- 暂无低额度通知、历史曲线、Zen 余额、多账号
- 刷新间隔最低 1 分钟，避免对接口造成压力

## 卸载

1. 菜单栏弹窗点电源图标退出
2. 删除 `/Applications/OpenCodeGoBar.app`
3. 可选：删除缓存与设置
   ```bash
   rm -rf ~/Library/Application\ Support/OpenCodeGoBar
   defaults delete com.oakstudio.opencodegobar
   ```

## 项目结构

```
Sources/OpenCodeGoCore/     凭据读取、接口客户端、解析、格式化、缓存
Sources/OpenCodeGoBar/      菜单栏 App（AppKit + SwiftUI）
Sources/OpenCodeGoBarSelfTest/  本地检查程序
packaging/                  Info.plist、AppIcon.icns
scripts/                    build.sh、test.sh、make-icon.swift
preview/                    弹窗的离屏渲染截图
```
