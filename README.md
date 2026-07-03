# Godot Latest Chinese Offline Docs Skill

[中文](#中文) · [English](#english)

---

## 中文

一个面向 Windows 的 Agent Skill，用于自动发现并构建最新版 Godot 中文优先离线 HTML 文档。已翻译内容显示中文，未翻译内容保留英文，并包含完整的类参考页面。

它既可以作为 Claude Code 等兼容 Agent Skills 的工具使用，也可以直接在普通 PowerShell 中运行。

### 功能

- 自动查询官方 `godotengine/godot-docs-l10n` 远程分支。
- 从 `N.x` 分支中选择数值最大的主版本，例如当前使用 `4.x`，未来出现 `5.x` 后自动切换。
- 构建 `zh_CN` HTML，保留 Sphinx 的英文 fallback。
- 验证每个英文源 `class_*.rst` 都生成了对应 HTML。
- 不创建 Windows 目录符号链接，无需管理员权限或开发者模式。
- 每次使用独立临时检出，不重置或清理用户已有的 Git 工作区。
- 构建失败或中断时保留已有成功产物，并保存日志与诊断现场。
- 发布新版本失败时自动恢复旧版本。
- 支持直连、标准代理环境变量和显式代理参数。

### 系统要求

- Windows 10/11。
- Windows PowerShell 5.1 或 PowerShell 7。
- Git for Windows。
- Python 3.12；默认使用 Windows `py` launcher。
- 能够访问 GitHub 和 Python 包索引。

### 直接运行

克隆仓库后执行：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1
```

默认工作目录：

```text
%USERPROFILE%\GodotDocsLatestZhCN
```

指定工作目录：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1 `
  -Workspace "D:\GodotDocsLatestZhCN"
```

### 代理配置

默认 `-Proxy Auto` 按顺序读取：

1. `HTTPS_PROXY`
2. `HTTP_PROXY`
3. `ALL_PROXY`
4. 未设置时直连

使用标准环境变量：

```powershell
$env:HTTPS_PROXY = "http://127.0.0.1:你的端口"
$env:HTTP_PROXY = "http://127.0.0.1:你的端口"
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1
```

显式指定代理：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1 `
  -Proxy "http://proxy.example:8080"
```

强制直连：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1 -Proxy ""
```

支持 `http://`、`https://`、`socks5://` 和 `socks5h://` URL。脚本不会猜测用户使用的代理软件、端口或协议。

### 在 Claude Code 中安装

复制到个人 Skill 目录：

```powershell
$source = (Get-Location).Path
$dest = Join-Path $HOME ".claude\skills\update-godot-zh-cn-offline-docs"

New-Item -ItemType Directory -Force -Path $dest | Out-Null
Copy-Item "$source\SKILL.md" "$dest\SKILL.md" -Force
Copy-Item "$source\scripts" "$dest\scripts" -Recurse -Force
```

然后在 Claude Code 中调用：

```text
/update-godot-zh-cn-offline-docs 更新最新版 Godot 中文离线文档
```

也可以使用自然语言触发：

```text
帮我更新最新版 Godot 中文离线文档。
```

### 输出

```text
<Workspace>\
├─ .venv\
├─ dist\
│  ├─ godot-latest-zh_CN\
│  │  ├─ index.html
│  │  ├─ classes\
│  │  └─ build-manifest.json
│  └─ archives\
├─ logs\
└─ runs\                 # 失败或中断时保留的诊断现场
```

入口文件：

```text
<Workspace>\dist\godot-latest-zh_CN\index.html
```

`build-manifest.json` 会记录实际构建分支、l10n commit、docs commit、类页面数量、Python 和 Sphinx 版本。

### 常见问题

#### 无法访问 GitHub

配置 `HTTPS_PROXY`、`HTTP_PROXY` 或 `ALL_PROXY`，或者通过 `-Proxy` 显式传入代理 URL。不要仅填写端口；必须提供完整 URL。

#### 找不到 `py`

传入已安装的 Python 可执行文件：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1 `
  -PythonLauncher "C:\Python312\python.exe"
```

#### 构建失败后怎么办

已有成功文档不会被替换。查看控制台中给出的 `logs` 日志和 `runs` 诊断目录，然后重新执行；下一次构建会使用新的临时检出。

### 项目结构

```text
.
├─ SKILL.md
├─ README.md
├─ agents\openai.yaml
└─ scripts\build_godot_zh_cn.ps1
```

### 范围说明

本项目只生成最新版中文优先 HTML，可作为 RAG 知识库的数据源。正文抽取、分块、内容哈希和 embedding 不在本项目范围内。

本项目不是 Godot Engine 官方项目。下载和生成的文档内容仍受对应上游项目许可证约束。

---

## English

A Windows-oriented Agent Skill that automatically discovers and builds the latest Chinese-first Godot offline HTML documentation. Translated content is displayed in Chinese, untranslated content falls back to English, and the complete class reference is included.

It can be used from Agent Skills-compatible clients such as Claude Code or executed directly in a regular PowerShell session.

### Features

- Queries the official `godotengine/godot-docs-l10n` remote repository.
- Selects the numerically highest `N.x` branch, such as `4.x`, and automatically moves to `5.x` when that branch becomes available.
- Builds `zh_CN` HTML while preserving Sphinx's English fallback.
- Verifies that every English source `class_*.rst` has a corresponding HTML page.
- Creates no Windows directory symlinks and requires neither administrator privileges nor Developer Mode.
- Uses an isolated temporary checkout for every build without resetting or cleaning an existing user Git worktree.
- Preserves the last successful output after build failures or interruptions and retains logs and diagnostic files.
- Restores the previous output if publication of a new build fails.
- Supports direct connections, standard proxy environment variables, and explicit proxy arguments.

### Requirements

- Windows 10/11.
- Windows PowerShell 5.1 or PowerShell 7.
- Git for Windows.
- Python 3.12; the Windows `py` launcher is used by default.
- Network access to GitHub and the Python package index.

### Run directly

Clone the repository, then run:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1
```

The default workspace is:

```text
%USERPROFILE%\GodotDocsLatestZhCN
```

Use a custom workspace:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1 `
  -Workspace "D:\GodotDocsLatestZhCN"
```

### Proxy configuration

The default `-Proxy Auto` mode checks, in order:

1. `HTTPS_PROXY`
2. `HTTP_PROXY`
3. `ALL_PROXY`
4. Direct connection when none is configured

Use standard environment variables:

```powershell
$env:HTTPS_PROXY = "http://127.0.0.1:YOUR_PORT"
$env:HTTP_PROXY = "http://127.0.0.1:YOUR_PORT"
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1
```

Specify a proxy explicitly:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1 `
  -Proxy "http://proxy.example:8080"
```

Force a direct connection:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1 -Proxy ""
```

The script accepts `http://`, `https://`, `socks5://`, and `socks5h://` URLs. It never guesses a user's proxy application, port, or protocol.

### Install in Claude Code

Copy the project into your personal Skill directory:

```powershell
$source = (Get-Location).Path
$dest = Join-Path $HOME ".claude\skills\update-godot-zh-cn-offline-docs"

New-Item -ItemType Directory -Force -Path $dest | Out-Null
Copy-Item "$source\SKILL.md" "$dest\SKILL.md" -Force
Copy-Item "$source\scripts" "$dest\scripts" -Recurse -Force
```

Invoke it from Claude Code:

```text
/update-godot-zh-cn-offline-docs Update the latest Chinese Godot offline documentation
```

Natural-language invocation is also supported:

```text
Update the latest Chinese Godot offline documentation.
```

### Output

```text
<Workspace>\
├─ .venv\
├─ dist\
│  ├─ godot-latest-zh_CN\
│  │  ├─ index.html
│  │  ├─ classes\
│  │  └─ build-manifest.json
│  └─ archives\
├─ logs\
└─ runs\                 # Retained diagnostics from failed or interrupted builds
```

Entry point:

```text
<Workspace>\dist\godot-latest-zh_CN\index.html
```

`build-manifest.json` records the selected branch, l10n commit, docs commit, class page count, Python version, and Sphinx version.

### Troubleshooting

#### GitHub is unreachable

Configure `HTTPS_PROXY`, `HTTP_PROXY`, or `ALL_PROXY`, or pass a complete proxy URL with `-Proxy`. A port number alone is not sufficient.

#### The `py` launcher is unavailable

Pass an installed Python executable:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1 `
  -PythonLauncher "C:\Python312\python.exe"
```

#### A build failed

The previous successful documentation remains untouched. Inspect the reported file under `logs` and the diagnostic directory under `runs`, then run the build again. The next run uses a fresh temporary checkout.

### Repository layout

```text
.
├─ SKILL.md
├─ README.md
├─ agents\openai.yaml
└─ scripts\build_godot_zh_cn.ps1
```

### Scope

This project only generates the latest Chinese-first HTML documentation and may be used as a source for a RAG knowledge base. Text extraction, chunking, content hashing, and embeddings are outside its scope.

This is not an official Godot Engine project. Downloaded and generated documentation remains subject to the licenses of the respective upstream projects.
