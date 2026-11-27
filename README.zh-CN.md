# TokenLedger

[English](README.md)

一个放在 Mac 右上角的本地 Token 计数器。菜单栏显示今天已记录的总量，点开可以看 Codex、Claude Code 和 Antigravity 各用了多少。应用使用 SwiftUI、Foundation 和系统 SQLite，无第三方包。

## 日常使用

双击 `build.command` 构建，然后打开 `build/TokenLedger.app`。界面跟随 macOS 的首选语言，支持简体中文和英文；更改语言后重新打开应用即可生效。首次启动要扫描本机已有记录，期间图标旁显示「—」。之后每分钟在后台刷新，面板右下角也可以手动刷新或退出。希望每次开机都能看到时，可将应用拖入「应用程序」，再在 macOS「系统设置 → 通用 → 登录项与扩展」里添加。

日、周、月都按 Mac 当前时区计算，每周从周一开始。左右箭头翻看历史。日视图显示最近七天的趋势。周视图按日期倒序列出当周已过日期的每日合计。月视图把整月排成七列日历，从周一到周日，每格显示当天的合计。今天有描边，未来日期留空用量。点击柱子、周清单或月历中的某一天可查看当天的平台明细。菜单栏、面板明细及趋势图提示在中文下使用「万」「亿」，英文下使用 K、M、B，最多保留一位小数并向下取整。低于对应语言的缩写门槛时显示整数。汇总范围是本机留存的记录，含缓存命中时处理的 Token。订阅额度和费用各有独立的计算方式。

「部分记录缺少计数」表示所选时段有记录未提供 Token 数，面板只合计可核实的用量。「部分记录」表示该时段有用量字段缺失、日期有歧义或文件读取失败。显示的是可确认的数量；菜单栏用 ≥ 标出下限。「暂无记录」表示尚未找到这个平台的有效计数。

## 修改与构建

用 Xcode 打开 `Package.swift`，选择 TokenLedger scheme 即可运行。双击 `build.command` 会在项目的 `build/` 目录生成自己的应用包。已运行的版本可从菜单退出，再双击新版本。构建需要 Xcode 16 或更新版本，或对应的命令行工具。应用支持 macOS 14 及更新系统，脚本按构建电脑的架构进行本地签名。

| 我想改什么 | 改哪里 |
| --- | --- |
| 菜单栏图标、今日数字 | `Sources/TokenLedger/TokenLedgerApp.swift` |
| 面板、颜色、趋势图、按钮、月历 | `Sources/TokenLedger/Dashboard.swift`、`MonthCalendar.swift` |
| 刷新间隔、日期范围、数字单位 | `Sources/TokenLedger/UsageStore.swift` |
| 某个平台的计数算法 | `Sources/TokenCore/` 下各自的 Reader |
| 数据目录、跨文件去重、统计汇总 | `Sources/TokenCore/UsageScanner.swift` |

添加平台时，扩展 `Provider` 枚举，编写对应的读取器，在 `UsageScanner` 里接入数据目录与读取函数，再给它指定界面颜色。面板按枚举自动生成列表。可用 Xcode 的 Test 操作（⌘U）或 `swift test` 运行回归测试。

## 计数口径

- **Codex** 从 `~/.codex/sessions` 和 `archived_sessions` 读取 token_count 事件。相邻累计值的差额计入事件当天，相同累计值跳过。每个文件的首条记录以及累计值重置时，只采用本次请求的 Token。缓存和推理已包含在日志总量中。
- **Claude Code** 从 `~/.claude/projects` 读取 assistant 消息，也扫描子代理记录。普通输入、缓存写入、缓存读取、输出各计一次。同一消息的多段流式记录、跨文件副本只保留一个请求，使用最大的已报告总数和最早的时间。[Anthropic 缓存计数说明](https://platform.claude.com/docs/en/build-with-claude/prompt-caching#tracking-cache-performance)
- **Antigravity** 从 `~/.gemini/antigravity/conversations` 等本地目录只读打开 SQLite。读取生成和步骤元数据，按会话与响应 ID 合并。用未缓存输入、缓存读取及总输出相加，输出已含思考。优先使用生成时间，再用响应和步骤标识匹配时间。跨天且无法确认归属的记录标记为不完整。这个本地格式可能随客户端升级变化。
- `CODEX_HOME`、`CLAUDE_CONFIG_DIR`、`GEMINI_CLI_HOME` 支持指定对应的绝对根目录。Finder 启动时使用图形会话的环境，默认路径适用于常规安装。

应用只在本机读文件，无登录、API Key 或网络请求。缓存仅保存在内存中，保留事件时间、数量与去重标识。会话被删除后，对应的历史会随刷新更新。
