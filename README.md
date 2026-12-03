# Clash 分流规则

供 macOS 和 Windows 上的 Clash Verge Rev 使用。Mac 端保留可读的 YAML 规则，Windows 端提供一份已展开的订阅扩展脚本。两台设备各自使用自己的节点订阅。

| 流量 | 出口 |
| --- | --- |
| Notion、FlowUs 的服务域名与桌面应用 | `DIRECT` |
| `shanghaitech.edu.cn` 及其子域、主机名含 `shanghaitech` 的站点 | `DIRECT` |
| Codex、ChatGPT、Antigravity 桌面应用，`codex` 和 `agy` CLI，以及对应的 AI 服务域名 | `Proxy` |
| 其余流量 | 继续匹配原订阅规则 |

本地网络和显式直连的服务域名排在进程规则前。例如，Codex 访问 `mcp.flowus.cn` 也会直连。校园域名使用系统 DNS，以便在校园网或已连校园 VPN 时解析校内地址。Clash 的域名规则匹配主机名。仅出现在网页路径中的关键字不会触发该规则。

## Windows 上使用

1. 安装 Clash Verge Rev，导入并激活自己的节点订阅，选「规则」模式。在「代理」页记下要使用的代理组名称。
2. 登录 GitHub，打开 [Windows 扩展脚本](windows/clash-rules.js)，点 **Copy raw file**。也可以下载仓库，在本地打开这个文件。
3. 在 Clash Verge Rev 的「订阅」页右键目标订阅，打开「编辑扩展脚本」。若里面只有默认的 `main` 函数，直接换成刚复制的脚本。若已有自定义逻辑，保留现有 `main`，从本仓库复制最后一个 `function main(config)` **之前**的内容，再让原有 `main` 对其结果调用 `applyClashRules`，例如将 `return config` 改为 `return applyClashRules(config)`。
4. 将脚本顶部的 `CLASH_RULES_PROXY` 设为第 1 步看到的实际组名，默认是 `Proxy`。保存后点击「重新激活订阅」。如使用多个订阅，请分别应用脚本。
5. 开启系统代理，分别打开 `app.notion.com` 和 `chatgpt.com`。在「连接」页查看**新连接**，预期分别显示 `DIRECT` 和所选代理组。若 CLI 没出现在连接页，先确认它连接了 Clash 的本机代理端口。端口可在 Clash Verge Rev 设置中查看。

Windows 脚本包含 `.exe` 进程名以及常见安装目录下的辅助进程规则。若某个应用使用了不同的可执行文件名，查看「连接」中的进程路径，再补对应规则。Windows 默认配置目录为 `%APPDATA%\io.github.clash-verge-rev.clash-verge-rev`，便携安装以「设置 → 配置目录」为准。[官方目录说明](https://www.clashverge.dev/privacy) · [订阅扩展用法](https://www.clashverge.dev/guide/extend.html)

## 在 Mac 上找到原文件

Finder 按 `⌘⇧G`，输入 `~/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev/profiles/`。

| 本机来源 | 仓库中的对应文件 |
| --- | --- |
| `Merge.yaml` 的 `rule-providers` | [服务域名列表](macos/rule-providers.yaml) |
| 当前订阅的 `rules` 扩展，文件名由上一级 `profiles.yaml` 映射 | [前置规则和进程规则](macos/subscription-rules.yaml) |
| `Script.js` | [校园 DNS 策略](macos/Script.js) |

`clash-verge.yaml` 是应用合成的运行配置。持久修改放在上述扩展里，可以随订阅重新激活和更新保留。[官方自定义规则说明](https://www.clashverge.dev/guide/rules.html)

## 更新仓库和 Windows 副本

在 Mac 上更新并验证规则后，在本仓库运行下列命令。导出工具从 `profiles.yaml` 查找**当前订阅**的规则，读取它引用的本地 inline 域名列表，再生成 Windows 脚本。若全局 `Script.js` 有变化，工具会提示先审核并更新 `macos/Script.js`。

```sh
ruby tools/sync.rb export
git diff
```

确认差异后提交并推送。

```sh
git add macos/ windows/clash-rules.js
git commit -m "Update Clash routing rules"
git push
```

Windows 上重新复制最新版脚本，保存并重新激活订阅。通过 Git 克隆仓库的用户可先运行 `git pull --ff-only`。Clash 使用保存到本机的扩展，GitHub 上的提交需要重新应用才生效。

也可以先在仓库里编辑 `macos/` 下的规则，再运行 `ruby tools/sync.rb build` 重新生成 Windows 文件。`build` 只生成仓库文件，部署回 Mac 时需将修改合并到对应的本机扩展。Windows 进程转换逻辑在 [sync.rb](tools/sync.rb)，脚本入口模板在 [windows.js.erb](tools/windows.js.erb)。
