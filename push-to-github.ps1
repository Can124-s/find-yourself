param([switch]$DryRun)

# 一键把「找自己」推送到 GitHub
# 用法：双击同目录下的 push-to-github.bat

$ErrorActionPreference = 'Continue'

function Write-Step([string]$text) {
    Write-Host ""
    Write-Host ">> $text" -ForegroundColor Cyan
}

function Stop-WithMessage([string]$text) {
    Write-Host ""
    Write-Host $text -ForegroundColor Red
    if (-not $DryRun) { Read-Host '按回车退出' }
    exit 1
}

try {
    Set-Location -Path $PSScriptRoot
    Write-Host "===== 推送到 GitHub ====="
    Write-Host "项目目录：$PWD"

    $git = @(
        'C:\Program Files\Git\cmd\git.exe',
        'C:\Program Files\Git\bin\git.exe',
        (Join-Path $env:LOCALAPPDATA 'Programs\Git\cmd\git.exe')
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1

    if (-not $git) {
        $cmd = Get-Command git -ErrorAction SilentlyContinue
        if ($cmd) { $git = $cmd.Source }
    }
    if (-not $git) {
        Stop-WithMessage '找不到 git.exe。请先安装 Git for Windows：https://git-scm.com/download/win'
    }
    Write-Host "git：$git  ($(& $git --version))"

    $remote = ''
    $probe = & $git remote get-url origin 2>&1
    if ($LASTEXITCODE -eq 0 -and $probe) {
        $remote = ($probe | Select-Object -First 1).ToString().Trim()
    }
    if ($remote) { Write-Host "远程仓库：$remote" } else { Write-Host "远程仓库：未设置" }

    $branch = (& $git branch --show-current 2>$null)
    Write-Host "当前分支：$branch"
    $dirty = (& $git status --porcelain 2>$null | Measure-Object).Count
    Write-Host "未提交改动：$dirty 项"

    if ($DryRun) {
        Write-Host ""
        Write-Host "（DryRun 模式：只检查环境，不推送）" -ForegroundColor Yellow
        exit 0
    }

    if (-not $remote) {
        Write-Step '设置远程仓库'
        $user = Read-Host '  你的 GitHub 用户名'
        if ([string]::IsNullOrWhiteSpace($user)) { Stop-WithMessage '用户名不能为空。' }
        $repo = Read-Host '  仓库名（直接回车 = find-yourself）'
        if ([string]::IsNullOrWhiteSpace($repo)) { $repo = 'find-yourself' }
        $url = "https://github.com/$user/$repo.git"
        & $git remote add origin $url | Out-Null
        Write-Host "  已设置为：$url" -ForegroundColor Green
        Write-Host ""
        Write-Host "  如果还没建仓库：先去 https://github.com/new 建一个 public 仓库，名字用 $repo（不要勾 README）" -ForegroundColor Yellow
        Read-Host '  建好后按回车继续'
    }

    Write-Step '推送'
    & $git branch -M main | Out-Null
    Write-Host '  （如果弹出 GitHub 登录窗口，请登录并授权）'
    & $git push -u origin main
    if ($LASTEXITCODE -ne 0) {
        Write-Host ""
        Write-Host '推送失败。常见原因：' -ForegroundColor Red
        Write-Host '  · 仓库还没创建 —— 去 https://github.com/new 建 public 仓库'
        Write-Host '  · 登录窗口被关掉 / 没授权'
        Write-Host '  · 网络需要代理 —— 先在 PowerShell 里设 $env:HTTPS_PROXY="http://127.0.0.1:端口"'
        Read-Host '按回车退出'
        exit 1
    }

    $remoteUrl = ((& $git remote get-url origin) | Select-Object -First 1).ToString().Trim()
    $web = $remoteUrl -replace '^https://github\.com/', '' -replace '\.git$', ''
    $parts = $web -split '/'
    Write-Host ""
    Write-Host "推送成功！" -ForegroundColor Green
    Write-Host ""
    Write-Host "最后两步（在浏览器里点）：" -ForegroundColor Yellow
    Write-Host "  1) https://github.com/$web/settings/pages  → Source 选 GitHub Actions"
    Write-Host "  2) https://github.com/$web/actions         → 等构建跑完（2-3 分钟）"
    Write-Host "  在线试玩：https://$($parts[0]).github.io/$($parts[1])/"
    Write-Host ""
    Write-Host "正在打开构建页面（看进度用）……" -ForegroundColor Cyan
    try { Start-Process "https://github.com/$web/actions" } catch { }
    try { Start-Sleep -Seconds 1; Start-Process "https://$($parts[0]).github.io/$($parts[1])/" } catch { }
    Read-Host '按回车退出'
}
catch {
    Write-Host ""
    Write-Host ("出错了：" + $_.Exception.Message) -ForegroundColor Red
    if (-not $DryRun) { Read-Host '按回车退出' }
    exit 1
}
