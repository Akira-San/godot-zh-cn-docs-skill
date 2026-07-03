<#
.SYNOPSIS
  自动发现并构建最新版 Godot 中文优先离线 HTML 文档。

.NOTES
  - 从 godot-docs-l10n 的 N.x 分支中选择数值最大的分支（例如 4.x，未来自动切换到 5.x）。
  - 每次使用独立临时检出，不重置或清理任何已有 Git 工作区。
  - 只在完整构建、校验和清理成功后替换当前成功产物。
#>

[CmdletBinding()]
param(
    [string]$Workspace = (Join-Path $env:USERPROFILE "GodotDocsLatestZhCN"),
    [string]$Proxy = "Auto",
    [string]$PythonLauncher = "py",
    [string]$PythonVersion = "3.12"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RepoUrl = "https://github.com/godotengine/godot-docs-l10n.git"
$Workspace = [IO.Path]::GetFullPath($Workspace)
$DistDir = Join-Path $Workspace "dist"
$ArchiveDir = Join-Path $DistDir "archives"
$CurrentDir = Join-Path $DistDir "godot-latest-zh_CN"
$RunsRoot = Join-Path $Workspace "runs"
$LogsDir = Join-Path $Workspace "logs"
$VenvDir = Join-Path $Workspace ".venv"
$VenvPython = Join-Path $VenvDir "Scripts\python.exe"
$RunId = "{0}-{1}" -f (Get-Date -Format "yyyyMMdd-HHmmss-fff"), ([guid]::NewGuid().ToString("N").Substring(0, 8))
$RunDir = Join-Path $RunsRoot $RunId
$RepoDir = Join-Path $RunDir "godot-docs-l10n"
$DocsDir = Join-Path $RepoDir "docs"
$StagingDir = Join-Path $RunDir "html"
$LogPath = Join-Path $LogsDir "build-$RunId.log"
$LockPath = Join-Path $Workspace ".build.lock"
$script:EffectiveProxy = ""
$script:ProxySource = "direct"

function Assert-Command {
    param([Parameter(Mandatory)][string]$Name)

    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "找不到命令：$Name"
    }
}

function Resolve-EffectiveProxy {
    if ([string]::IsNullOrWhiteSpace($Proxy)) {
        $script:ProxySource = "direct (explicit)"
        return ""
    }

    if ($Proxy -ieq "Auto") {
        foreach ($name in @("HTTPS_PROXY", "HTTP_PROXY", "ALL_PROXY")) {
            $value = [Environment]::GetEnvironmentVariable($name)
            if (-not [string]::IsNullOrWhiteSpace($value)) {
                $script:ProxySource = "environment variable $name"
                return $value.Trim()
            }
        }

        $script:ProxySource = "direct (no proxy environment variable)"
        return ""
    }

    $uri = $null
    if (-not [Uri]::TryCreate($Proxy, [UriKind]::Absolute, [ref]$uri)) {
        throw "代理地址无效：请使用 http://、https://、socks5:// 或 socks5h:// URL。"
    }
    if ($uri.Scheme -notin @("http", "https", "socks5", "socks5h")) {
        throw "不支持的代理协议：$($uri.Scheme)"
    }

    $script:ProxySource = "-Proxy parameter"
    return $Proxy
}

function Get-GitCommandArgs {
    param([Parameter(Mandatory)][string[]]$GitArgs)

    $result = @("-c", "http.version=HTTP/1.1")
    if (-not [string]::IsNullOrWhiteSpace($script:EffectiveProxy)) {
        $result += @("-c", "http.proxy=$script:EffectiveProxy", "-c", "https.proxy=$script:EffectiveProxy")
    }
    return @($result + $GitArgs)
}

function Invoke-Git {
    param([Parameter(Mandatory)][string[]]$GitArgs)

    $commandArgs = Get-GitCommandArgs -GitArgs $GitArgs
    & git @commandArgs
    if ($LASTEXITCODE -ne 0) {
        $displayArgs = @($commandArgs | ForEach-Object {
            if ($_ -like "http.proxy=*" -or $_ -like "https.proxy=*") { "<proxy>" } else { $_ }
        })
        throw "Git 命令失败：git $($displayArgs -join ' ')"
    }
}

function Invoke-GitCapture {
    param([Parameter(Mandatory)][string[]]$GitArgs)

    $commandArgs = Get-GitCommandArgs -GitArgs $GitArgs
    $output = @(& git @commandArgs)
    if ($LASTEXITCODE -ne 0) {
        throw "无法访问 GitHub。请检查网络；需要代理时设置 HTTPS_PROXY/HTTP_PROXY/ALL_PROXY，或传入 -Proxy '<代理 URL>'。"
    }
    return $output
}

function Get-GitText {
    param(
        [Parameter(Mandatory)][string]$RepoPath,
        [Parameter(Mandatory)][string[]]$GitArgs
    )

    $output = @(& git -C $RepoPath @GitArgs)
    if ($LASTEXITCODE -ne 0 -or $output.Count -eq 0) {
        throw "无法读取 Git 版本信息：$RepoPath"
    }
    return $output[-1].ToString().Trim()
}

function Resolve-LatestTranslationBranch {
    $refs = Invoke-GitCapture -GitArgs @("ls-remote", "--heads", $RepoUrl)
    $candidates = @()

    foreach ($line in $refs) {
        if ($line -match "refs/heads/(?<major>[0-9]+)\.x$") {
            $candidates += [pscustomobject]@{
                Major = [int]$Matches.major
                Branch = "$($Matches.major).x"
            }
        }
    }

    if ($candidates.Count -eq 0) {
        throw "远程仓库中没有找到 N.x 格式的翻译分支。"
    }

    return ($candidates | Sort-Object -Property Major -Descending | Select-Object -First 1).Branch
}

function Test-VenvHealthy {
    if (-not [IO.File]::Exists($VenvPython)) {
        return $false
    }

    try {
        & $VenvPython -c "import sys; assert sys.version_info[:2] == tuple(map(int, '$PythonVersion'.split('.')))" 2>$null
        return ($LASTEXITCODE -eq 0)
    }
    catch {
        return $false
    }
}

function New-Venv {
    if ((Split-Path -Leaf $PythonLauncher) -match "^py(?:\.exe)?$") {
        & $PythonLauncher "-$PythonVersion" -m venv $VenvDir
    }
    else {
        & $PythonLauncher -m venv $VenvDir
    }

    if ($LASTEXITCODE -ne 0 -or -not [IO.File]::Exists($VenvPython)) {
        throw "创建 Python $PythonVersion 虚拟环境失败。"
    }
    if (-not (Test-VenvHealthy)) {
        throw "虚拟环境的 Python 版本不是要求的 $PythonVersion。"
    }
}

function Ensure-Venv {
    if (Test-VenvHealthy) {
        return
    }

    if ([IO.Directory]::Exists($VenvDir)) {
        $invalidVenv = "$VenvDir.invalid-$RunId"
        Move-Item -LiteralPath $VenvDir -Destination $invalidVenv
        Write-Warning "旧虚拟环境无效，已保留到：$invalidVenv"
    }

    New-Venv
}

function Install-Requirements {
    param([Parameter(Mandatory)][string]$RequirementsPath)

    $pipArgs = @("-m", "pip", "install", "--disable-pip-version-check")
    if (-not [string]::IsNullOrWhiteSpace($script:EffectiveProxy)) {
        $pipArgs += @("--proxy", $script:EffectiveProxy)
    }
    $pipArgs += @("-r", $RequirementsPath)

    & $VenvPython @pipArgs
    if ($LASTEXITCODE -ne 0) {
        throw "安装 Godot 文档构建依赖失败。"
    }
}

function Apply-WindowsClassesPatch {
    param([Parameter(Mandatory)][string]$ConfPath)

    $utf8 = [Text.UTF8Encoding]::new($false, $true)
    $conf = [IO.File]::ReadAllText($ConfPath, $utf8)

    if ($conf -match 'shutil\.copytree\("\.\./classes/" \+ language, "classes"\)') {
        return
    }

    $pattern = '(?m)^if is_i18n and os\.path\.exists\("\.\./classes/" \+ language\):\r?\n[ \t]+shutil\.rmtree\("classes"\)\r?\n[ \t]+os\.symlink\("\.\./classes/" \+ language, "classes"\)'
    $regex = [regex]::new($pattern)
    if ($regex.Matches($conf).Count -ne 1) {
        throw "无法唯一识别 docs/conf.py 的 classes 符号链接逻辑；已停止，避免错误构建。"
    }

    $replacement = @'
if is_i18n and os.path.exists("../classes/" + language):
    # Windows-safe: copy translated class sources instead of creating a directory symlink.
    if os.path.lexists("classes"):
        if os.path.islink("classes"):
            os.unlink("classes")
        else:
            shutil.rmtree("classes")
    shutil.copytree("../classes/" + language, "classes")
'@.TrimEnd()

    $patched = $regex.Replace($conf, $replacement, 1)
    [IO.File]::WriteAllText($ConfPath, $patched, [Text.UTF8Encoding]::new($false))
}

function Assert-CompleteBuild {
    param(
        [Parameter(Mandatory)][string[]]$ExpectedClassHtml,
        [Parameter(Mandatory)][string]$HtmlDir
    )

    $indexPath = Join-Path $HtmlDir "index.html"
    $outputClassesDir = Join-Path $HtmlDir "classes"
    if (-not [IO.File]::Exists($indexPath)) {
        throw "构建产物缺少 index.html。"
    }
    if (-not [IO.Directory]::Exists($outputClassesDir)) {
        throw "构建产物缺少 classes 目录。"
    }

    if ($ExpectedClassHtml.Count -eq 0) {
        throw "源文档中没有找到 class_*.rst，无法验证类参考完整性。"
    }

    $missing = @()
    foreach ($htmlName in $ExpectedClassHtml) {
        if (-not [IO.File]::Exists((Join-Path $outputClassesDir $htmlName))) {
            $missing += $htmlName
        }
    }

    if ($missing.Count -gt 0) {
        $sample = ($missing | Select-Object -First 10) -join ", "
        throw "类参考不完整：缺少 $($missing.Count) 个页面。示例：$sample"
    }

    return $ExpectedClassHtml.Count
}

function Publish-Build {
    param(
        [Parameter(Mandatory)][string]$SourceDir,
        [Parameter(Mandatory)][string]$Branch
    )

    $safeBranch = $Branch -replace '[^0-9A-Za-z._-]', '_'
    $backupDir = Join-Path $ArchiveDir "godot-$safeBranch-zh_CN-$RunId"
    $hasBackup = $false
    $published = $false

    try {
        if ([IO.Directory]::Exists($CurrentDir)) {
            Move-Item -LiteralPath $CurrentDir -Destination $backupDir
            $hasBackup = $true
        }
        Move-Item -LiteralPath $SourceDir -Destination $CurrentDir
        $published = $true
    }
    finally {
        if (-not $published -and $hasBackup -and -not [IO.Directory]::Exists($CurrentDir)) {
            try {
                Move-Item -LiteralPath $backupDir -Destination $CurrentDir
            }
            catch {
                Write-Error "发布失败，且旧产物自动恢复失败；旧产物仍位于：$backupDir"
            }
        }
    }
}

Assert-Command -Name "git"
Assert-Command -Name $PythonLauncher

New-Item -ItemType Directory -Force -Path $Workspace, $DistDir, $ArchiveDir, $RunsRoot, $LogsDir | Out-Null

$lockStream = $null
$transcriptStarted = $false
$buildSucceeded = $false
$oldReadTheDocsLanguage = $env:READTHEDOCS_LANGUAGE
$oldSphinxTags = $env:SPHINX_TAGS

try {
    try {
        $lockStream = [IO.File]::Open($LockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    }
    catch [IO.IOException] {
        throw "同一工作目录已有构建正在运行：$Workspace"
    }

    Start-Transcript -LiteralPath $LogPath -Append | Out-Null
    $transcriptStarted = $true

    New-Item -ItemType Directory -Force -Path $RunDir | Out-Null
    [IO.File]::WriteAllText((Join-Path $RunDir ".godot-docs-build-run"), $RunId, [Text.Encoding]::ASCII)

    $script:EffectiveProxy = Resolve-EffectiveProxy
    if ([string]::IsNullOrWhiteSpace($script:EffectiveProxy)) {
        Write-Host "网络方式：直连（$script:ProxySource）"
    }
    else {
        Write-Host "网络方式：代理（$script:ProxySource）"
    }

    Write-Host "[1/7] 查询最新版 Godot 中文文档分支..."
    $branch = Resolve-LatestTranslationBranch
    Write-Host "选择分支：$branch"

    Write-Host "[2/7] 克隆 $branch 与其 docs 子模块..."
    Invoke-Git -GitArgs @(
        "clone", "--branch", $branch, "--single-branch", "--depth", "1",
        "--recurse-submodules", "--shallow-submodules", $RepoUrl, $RepoDir
    )
    Invoke-Git -GitArgs @("-C", $RepoDir, "submodule", "sync", "--recursive")
    Invoke-Git -GitArgs @("-C", $RepoDir, "submodule", "update", "--init", "--recursive", "--depth", "1")

    if (-not [IO.File]::Exists((Join-Path $DocsDir "conf.py"))) {
        throw "docs 子模块不完整：缺少 conf.py。"
    }
    if (-not [IO.Directory]::Exists((Join-Path $RepoDir "classes\zh_CN"))) {
        throw "翻译仓库缺少 classes\zh_CN。"
    }

    Write-Host "[3/7] 准备 Python 虚拟环境..."
    Ensure-Venv

    Write-Host "[4/7] 安装/确认 Sphinx 构建依赖..."
    Install-Requirements -RequirementsPath (Join-Path $DocsDir "requirements.txt")

    Write-Host "[5/7] 应用 Windows classes 复制补丁..."
    $expectedClassHtml = @(
        Get-ChildItem -LiteralPath (Join-Path $DocsDir "classes") -File -Filter "class_*.rst" |
            ForEach-Object { [IO.Path]::ChangeExtension($_.Name, ".html") }
    )
    if ($expectedClassHtml.Count -eq 0) {
        throw "英文源文档中没有找到 class_*.rst，拒绝构建不完整类参考。"
    }
    Apply-WindowsClassesPatch -ConfPath (Join-Path $DocsDir "conf.py")

    Write-Host "[6/7] 构建并校验中文优先 HTML..."
    New-Item -ItemType Directory -Force -Path $StagingDir | Out-Null
    $env:READTHEDOCS_LANGUAGE = "zh_CN"
    $env:SPHINX_TAGS = "i18n"

    Push-Location $DocsDir
    try {
        & $VenvPython -m sphinx -E -a -b html "." $StagingDir "-j" "1"
        if ($LASTEXITCODE -ne 0) {
            throw "Sphinx 构建失败。"
        }
    }
    finally {
        Pop-Location
    }

    $classHtmlCount = Assert-CompleteBuild -ExpectedClassHtml $expectedClassHtml -HtmlDir $StagingDir
    $l10nCommit = Get-GitText -RepoPath $RepoDir -GitArgs @("rev-parse", "HEAD")
    $docsCommit = Get-GitText -RepoPath $DocsDir -GitArgs @("rev-parse", "HEAD")
    $pythonInfo = (& $VenvPython --version 2>&1 | Select-Object -Last 1).ToString().Trim()
    $sphinxInfo = (& $VenvPython -m sphinx --version 2>&1 | Select-Object -Last 1).ToString().Trim()

    $manifest = [ordered]@{
        branch = $branch
        channel = "latest"
        language = "zh_CN"
        built_at = (Get-Date).ToString("o")
        l10n_commit = $l10nCommit
        docs_commit = $docsCommit
        class_html_count = $classHtmlCount
        python = $pythonInfo
        sphinx = $sphinxInfo
    }
    $manifestJson = $manifest | ConvertTo-Json
    [IO.File]::WriteAllText(
        (Join-Path $StagingDir "build-manifest.json"),
        $manifestJson,
        [Text.UTF8Encoding]::new($false)
    )

    Write-Host "[7/7] 原子发布成功产物..."
    Publish-Build -SourceDir $StagingDir -Branch $branch
    $buildSucceeded = $true

    Write-Host "完成：$CurrentDir"
    Write-Host "分支：$branch"
    Write-Host "l10n commit：$l10nCommit"
    Write-Host "docs commit：$docsCommit"
    Write-Host "class HTML：$classHtmlCount"
    Write-Host "日志：$LogPath"
}
finally {
    $env:READTHEDOCS_LANGUAGE = $oldReadTheDocsLanguage
    $env:SPHINX_TAGS = $oldSphinxTags

    if ($transcriptStarted) {
        try { Stop-Transcript | Out-Null } catch { Write-Warning "停止构建日志失败：$($_.Exception.Message)" }
    }
    if ($lockStream) {
        $lockStream.Dispose()
    }
    if ([IO.File]::Exists($LockPath)) {
        Remove-Item -LiteralPath $LockPath -Force -ErrorAction SilentlyContinue
    }

    if ($buildSucceeded -and [IO.File]::Exists((Join-Path $RunDir ".godot-docs-build-run"))) {
        try {
            Remove-Item -LiteralPath $RunDir -Recurse -Force
        }
        catch {
            Write-Warning "成功构建的临时目录清理失败，可稍后手动删除：$RunDir"
        }
    }
    elseif ([IO.Directory]::Exists($RunDir)) {
        Write-Warning "构建未完成；诊断现场已保留：$RunDir"
        Write-Warning "已有成功产物未被替换：$CurrentDir"
    }
}
