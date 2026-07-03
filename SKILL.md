---
name: update-godot-zh-cn-offline-docs
description: 自动发现并构建最新版 Godot 中文优先离线文档，供离线阅读或作为中文 Godot RAG 知识库的最新文档源。用户要求“更新中文 Godot 离线文档”“编译最新版 Godot 中文文档”或“更新中文 Godot RAG 知识库”时使用；自动选择 godot-docs-l10n 数值最大的 N.x 分支，包含完整类参考，并在 Windows 普通权限 PowerShell 下安全重复执行。
---

# 更新最新版 Godot 中文离线文档

运行 `scripts/build_godot_zh_cn.ps1`。本 Skill 只生成最新版中文优先 HTML；RAG 的正文抽取、分块和 embedding 由后续流程处理。

## 版本选择

脚本每次查询官方 `godotengine/godot-docs-l10n` 的远程分支，只接受 `N.x` 格式并选择数值最大的主版本：

- Godot 4.7、4.8 等 4 系列更新继续使用滚动的 `4.x`。
- 官方翻译仓库将来提供 `5.x` 后，脚本自动改为构建 `5.x`。
- 不选择 `master` 或其他开发分支，也不构建历史版本。

## 执行

默认使用标准代理环境变量；未设置时直连：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1 `
  -Workspace "$env:USERPROFILE\GodotDocsLatestZhCN"
```

`Auto` 模式按顺序读取 `HTTPS_PROXY`、`HTTP_PROXY`、`ALL_PROXY`。也可以显式指定任意兼容的 HTTP、HTTPS 或 SOCKS 代理：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1 `
  -Proxy "http://proxy.example:8080"
```

强制直连，不读取代理环境变量：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1 -Proxy ""
```

使用非 `py` 启动器时传入 Python 可执行文件；此时脚本不附加 `-3.12`：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_godot_zh_cn.ps1 `
  -PythonLauncher "C:\Python312\python.exe"
```

## 行为保证

- 每次构建使用唯一临时检出，不重置或清理已有 Git 工作区。
- 临时复制 `classes\zh_CN`，不要求管理员权限、开发者模式或目录符号链接权限。
- 中断或失败时保留诊断现场，不替换已有成功 HTML；下次运行使用新目录继续。
- 校验每个源 `class_*.rst` 都有对应 HTML 后才发布。
- 发布失败时恢复旧的 current；同一工作目录禁止并发构建。
- 复用健康的 Python 虚拟环境，日志与 HTML、归档和临时目录相互隔离。

## 输出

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
└─ runs\                 # 仅保留失败或中断的诊断现场
```

入口：`<Workspace>\dist\godot-latest-zh_CN\index.html`。

## 使用约束

- 需要 Git for Windows、Python 3.12 和网络访问。
- 默认 `-Proxy Auto`：使用标准代理环境变量，否则直连；显式 `-Proxy` 同时用于 Git 与 pip。
- 网络失败且用户没有提供代理信息时，先询问用户使用的代理 URL；不要猜测代理软件、端口或协议。
- 不要并发调用同一个 Workspace。
- 构建失败时读取控制台给出的日志与诊断目录；不要删除当前成功产物。
