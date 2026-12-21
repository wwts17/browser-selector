# Browser Selector

[English](README.md) · 简体中文

[![持续集成](https://github.com/wwts17/browser-selector/actions/workflows/ci.yml/badge.svg)](https://github.com/wwts17/browser-selector/actions/workflows/ci.yml)
[![最新版本](https://img.shields.io/github/v/release/wwts17/browser-selector)](https://github.com/wwts17/browser-selector/releases/latest)
[![许可证](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**macOS 原生书签管理器和浏览器选择器。** 你可以指定 Chrome 的工作资料打开公司后台，用 Safari 打开个人网站，其他链接则在打开时选择浏览器。

可以单独使用书签管理功能，也可以将 Browser Selector 设为默认浏览器，接收来自终端和其他应用的链接。

## 功能

- 搜索、整理和导入书签，支持多级文件夹和单条书签的打开偏好。
- 按主机名或通配符自动分配浏览器，未匹配时弹出选择框。
- 选择 Chrome 或 Brave 的现有个人资料，按需启用无痕模式。
- 打开本地 HTML 文件，按顺序处理多个链接，直接从选择框收藏网址。
- 支持键盘导航、简体中文和英语，可选跟随系统、浅色或深色外观。

## 界面截图

| 浅色 · 普通浏览 | 深色 · 无痕浏览 |
| --- | --- |
| ![浅色选择框中选中 Chrome 打开 Swift 文档](docs/images/chooser-light.png) | ![深色选择框中选中 Brave 的工作资料并开启无痕模式](docs/images/chooser-dark.png) |

## 系统要求

- macOS 14 或更高版本
- 从源码构建需要包含 Swift 6 的 Xcode 或 Command Line Tools
- 至少安装一个同时支持 HTTP 和 HTTPS 的浏览器

## 安装

### 下载通用版本

1. 从 [Releases](https://github.com/wwts17/browser-selector/releases/latest) 下载 macOS ZIP 和 `SHA256SUMS.txt`。同一份安装包支持 Apple Silicon 和 Intel。
2. 在下载目录运行 `shasum -a 256 -c SHA256SUMS.txt`，确认 ZIP 校验通过。
3. 解压 ZIP，将 **Browser Selector** 移到「应用程序」。

应用使用临时签名，未经 Apple 公证。如果 macOS 拦截下载的应用，可以按下方说明从源码构建。从本地开发版升级时，请在移动应用后检查网页和 HTML 文件的默认打开方式。公开版使用新的应用标识，沿用原来的本地数据目录。

### 从源码构建

在项目目录中运行以下命令。重新构建前，请先退出正在运行的旧版本。

```sh
./Scripts/build.sh
open "dist/Browser Selector.app"
```

脚本会生成适用于当前 Mac 的应用包并校验签名。运行 `./Scripts/package.sh` 可生成通用 ZIP 和 SHA-256 校验文件。请先把应用移到固定位置，再设为默认浏览器。

## 快速上手

1. 首次直接启动 Browser Selector 时，点「设为默认」并在 macOS 中确认，即可接收网页链接和 HTML 文件。只使用书签库可以点「取消」。
2. 按 **⌘,** 进入「通用设置」。检查「网页链接」和「HTML 文件」下方的应用名称。绿色勾和 **BrowserSelector** 表示关联已生效。这里可以分别更改两项设置，macOS 有时会同时切换两项。默认语言为简体中文，也可切换为 English。
3. 点「测试链接」，用 `https://example.com/` 预览选择框。按 **Esc** 取消。要验证系统默认浏览器是否生效，在终端运行 `open 'https://example.com/'`。

在移动应用前，也可以从项目目录运行以下命令，单次试用选择框，保留原有系统默认设置。

```sh
open -a "$PWD/dist/Browser Selector.app" 'https://example.com/?demo=1#test'
open -a "$PWD/dist/Browser Selector.app" "$PWD/Examples/check.html"
```

在访达双击[离线测试页](Examples/check.html) 可验证 HTML 文件的关联。

直接启动应用会打开书签库。关闭主窗口后应用继续运行，点 Dock 图标可回到原来的页面，右键菜单可搜索、添加书签或进入设置。仅因外部链接启动时，处理完队列会自动退出。在此期间打开主窗口，应用会继续运行。

## 书签管理

选择「文件 → 添加书签」，输入 HTTP 或 HTTPS 网址。名称留空时使用主机名。网址不能内嵌用户名或密码。打开方式可选「每次询问」，也可为这条书签指定浏览器、个人资料和浏览模式。

单击标题打开网页，单击行内空白处选中书签。行尾菜单支持使用其他浏览器打开、编辑、复制网址、重新命名、移动和删除。清空搜索后，可拖动书签排序或移入文件夹。删除文件夹时，确认后会同时删除其中的内容。

**导入书签**时，先从浏览器导出 HTML 文件，再选择「文件 → 导入书签」。也可以使用[示例书签](Examples/bookmarks.html) 试用。应用在本地解析文件，保留层级和顺序，合并同路径文件夹，跳过同一文件夹下的重复网址。已有书签的名称和偏好保持不变，导入不会修改原浏览器的书签。

## 选择浏览器

打开书签时，选择框展示名称和目标域名。外部网址显示主机名和路径，本地文件显示文件名和目录。将光标停在标题区域可查看去掉账号密码的地址。查询参数和锚点在简洁预览中隐藏，实际打开时会完整保留。

- 单击浏览器，或用方向键选择后按回车。排队数量只计算当前请求之后的项目。按 Esc 仅取消当前一项。
- 「记住此书签」只影响这条书签。「记住此主机」为外部链接创建或更新网站规则。成功交给浏览器后才会保存。临时切换可选「使用其他浏览器打开」。
- 打开外部网页链接时，点书签图标即可收藏网址。保存后继续处理原来的请求。
- 点齿轮进入设置。关闭主窗口，或选择「窗口 → 选择浏览器」可回到选择框。

### 个人资料与无痕模式

Chrome 和 Brave 支持选择个人资料和无痕模式。「默认」由浏览器自行决定使用哪个资料。其他浏览器按各自设置打开，开启无痕模式后在选择框中不可选。

如果没有找到资料，请在选择框中右键点 Chrome 或 Brave，选择「管理个人资料」。当自动读取受限时，可点「导入资料」选择浏览器的 `Local State` 文件，也可点「手动添加」关联已有目录。在 `chrome://version` 或 `brave://version` 查找「个人资料路径」，只需填写最后一级目录名，如 `Default` 或 `Profile 1`。移除关联不会删除浏览器中的资料。

## 网站规则

规则用于外部网页链接。书签遵循各自的打开偏好，包括「每次询问」。本地 HTML 文件始终手动选择。

| 规则 | 匹配范围 |
| --- | --- |
| `example.com` | 仅此主机名 |
| `*.example.com` | 任意层级的子域名，不含 `example.com` |
| `*.dev.example.com` | 比 `*.example.com` 更具体，优先匹配 |
| `localhost` | 此主机的所有端口 |
| `127.0.0.1` 或 `::1` | 分别匹配对应的 IP 地址 |

精确主机名优先，其次采用匹配范围最具体的通配符。匹配时忽略大小写、末尾的点、协议、端口、路径和查询参数。要覆盖根域名及所有子域名，请同时添加 `example.com` 和 `*.example.com`。

## 快捷键

快捷键只在应用内生效。可在「帮助 → 快捷键」中查看当前语言的说明。

| 按键 | 操作 |
| --- | --- |
| ⌘1–4 / ⌘, | 切换页面 / 打开设置 |
| Tab / ⇧Tab | 正向 / 反向切换焦点 |
| ↑ ↓ / ← → | 选择项目 / 折叠或展开文件夹 |
| ⌘F / Esc | 搜索书签 / 清空搜索 |
| ↩ / ⌥↩ | 打开选中项 / 选择其他浏览器 |
| ⌘N / ⇧⌘N / ⇧⌘O | 添加书签 / 新建文件夹 / 导入 HTML |
| ⌘E / ⇧↩ 或 F2 | 编辑 / 重新命名选中项 |
| ⌘C / ⌘⌫ | 复制网址 / 确认删除 |
| 方向键后按 ↩ / 1–9 | 选择浏览器 / 按位置打开 |
| 选择框中的 ⌘D / Esc | 收藏外部网页链接 / 取消当前项 |
| ⌘M / ⌘H / ⌘W / ⌘Q | 最小化 / 隐藏 / 关闭窗口 / 退出 |

## 隐私与数据存储

数据保存在 `~/Library/Application Support/BrowserSelector/`，建议一并备份以下两个文件。

| 文件 | 内容 |
| --- | --- |
| `bookmarks.json` | 文件夹、网址和每条书签的打开偏好 |
| `settings.json` | 语言、外观、网站规则、手动关联的个人资料和原默认应用 |

应用会读取本机浏览器的个人资料元数据，用于识别现有资料。应用不记录浏览历史，也不上传书签或设置。保存的网址可能包含查询参数，请妥善保管备份。

## 开发

项目使用 Swift Package Manager、AppKit 和 SwiftUI，无第三方依赖。在项目根目录运行 `swift test`。测试涵盖链接分配、存储、导入、界面、菜单、翻译键、格式参数和仓库语言规范。

代码、注释、示例和提交信息统一使用英文。翻译放在 `Resources/*.lproj`，国际化测试样例放在 `Tests/SelectorCoreTests/i18n`。功能变化时同步更新两份 README。

若要使用公开测试链接和示例资料重新生成截图，请在 `/Applications` 已安装 Chrome、Brave 和 Safari 的 Mac 上运行以下命令。

```sh
BROWSER_SELECTOR_SCREENSHOTS="$PWD/docs/images" swift test --filter compactChooserLayout
```

## 常见问题

- **链接跳过了选择框。** 先检查「通用设置」里的「网页链接」，再检查网站规则和书签偏好。使用 GitHub CLI 时，还要检查 `GH_BROWSER`、`BROWSER` 和 `gh config get browser`。明确指定浏览器的命令、浏览器内部跳转、内置网页和由其他应用处理的通用链接可能绕过默认浏览器。
- **浏览器或个人资料不可用。** 在「通用设置」和「个人资料」中刷新，修复或停用失效规则。无痕启动失败时，应用会重新询问，避免自动改用普通窗口。
- **恢复默认设置或卸载。** 删除应用前，在「通用设置」中分别恢复「网页链接」和「HTML 文件」。原应用不可用时，可在系统设置中另选默认浏览器。对于 HTML 文件，在访达中打开「显示简介 → 打开方式 → 全部更改」。

## 项目

[更新记录](CHANGELOG.md) · [参与贡献](CONTRIBUTING.md) · [安全策略](SECURITY.md) · [MIT 许可证](LICENSE)
