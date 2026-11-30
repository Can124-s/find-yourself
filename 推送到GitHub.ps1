# 一键把「找自己」推送到 GitHub
# 用法：右键本文件 → 使用 PowerShell 运行（或双击旁边的 .bat）

$ErrorActionPreference = 'Stop'
$git = 'C:\Program Files\Git\cmd\git.exe'

if (-not (Test-Path $git)) {
    Write-Host '找不到 git.exe，请先安装 Git for Windows：https://git-scm.com/download/win' -ForegroundColor Red
    Read-Host '按回车退出'
    exit 1
}

# 切到脚本所在目录（项目根目录）
Set-Location -Path $PSScriptRoot
Write-Host "项目目录：$PWD" -ForegroundColor Cyan

# 1) 配置远程仓库
$remote = (& $git remote get-url origin 2>$null)
if (-not $remote) {
    $user = Read-Host '请输入你的 GitHub 用户名（例如 aaron222）'
    if ([string]::IsNullOrWhiteSpace($user)) { Write-Host '用户名不能为空' -ForegroundColor Red; Read-Host '按回车退出'; exit 1 }
    $repo = Read-Host '请输入仓库名（直接回车默认 find-yourself）'
    if ([string]::IsNullOrWhiteSpace($repo)) { $repo = 'find-yourself' }
    $url = "https://github.com/$user/$repo.git"
    & $git remote add origin $url
    Write-Host "已设置远程仓库：$url" -ForegroundColor Green
    Write-Host ''
    Write-Host "提醒：请先在浏览器打开 https://github.com/new 创建名为 $repo 的 public 仓库（不要勾选 README）" -ForegroundColor Yellow
    Read-Host '创建好后按回车继续推送'
} else {
    Write-Host "远程仓库已存在：$remote" -ForegroundColor Green
}

# 2) 确保在 main 分支
& $git branch -M main

# 3) 推送（会弹出浏览器让你登录 GitHub）
Write-Host ''
Write-Host '开始推送……（如果弹出 GitHub 登录窗口，请登录并授权）' -ForegroundColor Cyan
& $git push -u origin main

if ($LASTEXITCODE -eq 0) {
    $remoteUrl = (& $git remote get-url origin)
    $web = $remoteUrl -replace '^https://github.com/', '' -replace '\.git$', ''
    $parts = $web -split '/'
    Write-Host ''
    Write-Host '推送成功！' -ForegroundColor Green
    Write-Host ''
    Write-Host '接下来最后一步（在浏览器里点几下）：' -ForegroundColor Yellow
    Write-Host "  1. 打开 https://github.com/$web/settings/pages"
    Write-Host "  2. Source 选「GitHub Actions」（不用保存）"
    Write-Host "  3. 打开 https://github.com/$web/actions 等构建跑完（约 2-3 分钟）"
    Write-Host "  4. 在线试玩地址：https://$($parts[0]).github.io/$($parts[1])/"
} else {
    Write-Host ''
    Write-Host '推送失败，常见原因：' -ForegroundColor Red
    Write-Host '  · 仓库还没创建（先去 https://github.com/new 建一个 public 仓库）'
    Write-Host '  · 登录窗口被关掉或没授权'
    Write-Host '  · 网络需要代理'
}

Write-Host ''
Read-Host '按回车退出'