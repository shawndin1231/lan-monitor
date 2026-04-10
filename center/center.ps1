<#
.SYNOPSIS
    Center 脚本：聚合数据、离线判定、生成看板、可选上传到远端 Linux
#>

$ErrorActionPreference = "Stop"

# 获取脚本所在目录并加载配置
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
$ConfigFile = Join-Path $ScriptDir "config.json"

if (-not (Test-Path $ConfigFile)) {
    Write-Host "找不到配置文件: $ConfigFile"
    exit 1
}

# 读取并解析 config.json，确保支持 UTF-8
$ConfigJson = Get-Content -Path $ConfigFile -Raw -Encoding UTF8
$Config = $ConfigJson | ConvertFrom-Json

$SharedDir = $Config.shared_dir
$HeartbeatTimeout = $Config.heartbeat_timeout_minutes
$OutputHtml = $Config.output_html
$UploadToRemote = $Config.upload_to_remote
$RefreshInterval = $Config.refresh_interval_seconds
if ($null -eq $RefreshInterval) { $RefreshInterval = 60 }

# 确保共享目录存在
if (-not (Test-Path $SharedDir)) {
    Write-Host "数据目录不存在，尝试创建: $SharedDir"
    New-Item -ItemType Directory -Force -Path $SharedDir | Out-Null
}

$Files = Get-ChildItem -Path $SharedDir -Filter "*.json" -File

$NormalCount = 0
$WarningCount = 0
$ErrorCount = 0
$OfflineCount = 0

$MachineHtml = ""
$Now = Get-Date

foreach ($File in $Files) {
    try {
        $DataJson = Get-Content -Path $File.FullName -Raw -Encoding UTF8
        $Data = $DataJson | ConvertFrom-Json
        
        $MachineName = $Data.machine_name
        $Ip = $Data.ip_address
        
        $LastUpdateStr = $Data.timestamp
        $LastUpdate = [DateTime]::Parse($LastUpdateStr)
        
        $Status = $Data.status_summary
        if (-not $Status) { $Status = "正常" }
        
        $StatusKey = "normal"
        if ($Status -eq "正常") { $StatusKey = "normal" }
        elseif ($Status -eq "告警") { $StatusKey = "error" }
        else { $StatusKey = "normal" }
        
        # 判断离线状态
        $TimeSpan = $Now - $LastUpdate
        if ($TimeSpan.TotalMinutes -ge $HeartbeatTimeout) {
            $StatusKey = "offline"
            $Status = "离线"
        }
        
        # 统计数量与分配 CSS 类
        $BorderClass = ""
        $StatusText = $Status
        switch ($StatusKey) {
            "normal" { $NormalCount++; $BorderClass = "border-normal" }
            "warning" { $WarningCount++; $BorderClass = "border-warning" }
            "error" { $ErrorCount++; $BorderClass = "border-error" }
            "offline" { $OfflineCount++; $BorderClass = "border-offline" }
            default { $NormalCount++; $BorderClass = "border-normal" }
        }
        
        # 解析详细检查项
        $DetailsHtml = ""
        if ($Data.checks) {
            foreach ($Check in $Data.checks) {
                $Key = $Check.module
                $Message = $Check.message
                $DetailsHtml += "<div class='detail-item'><strong>$Key:</strong> $Message</div>"
            }
        }
        
        $MachineHtml += @"
        <div class="machine-card $BorderClass">
            <div class="machine-header">
                <span>$MachineName <span class="machine-ip">($Ip)</span></span>
                <span class="machine-time">$StatusText | $LastUpdateStr</span>
            </div>
            <div class="details">
                $DetailsHtml
            </div>
        </div>
"@
    } catch {
        Write-Host "解析文件失败: $($File.FullName) - $_"
    }
}

$CurrentTime = $Now.ToString("yyyy-MM-dd HH:mm:ss")

# 构建 HTML 模板
$HtmlContent = @"
<!DOCTYPE html>
<html lang="zh-CN">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <meta http-equiv="refresh" content="$RefreshInterval">
    <title>局域网监控看板</title>
    <style>
        body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif; margin: 0; padding: 16px; background: #f4f7f6; }
        .header { text-align: center; margin-bottom: 24px; }
        .stats { display: flex; flex-wrap: wrap; gap: 16px; justify-content: center; margin-bottom: 24px; }
        .stat-card { flex: 1 1 120px; padding: 16px; border-radius: 8px; text-align: center; color: white; box-shadow: 0 2px 4px rgba(0,0,0,0.1); }
        .bg-normal { background: #28a745; }
        .bg-warning { background: #ffc107; color: #333; }
        .bg-error { background: #dc3545; }
        .bg-offline { background: #6c757d; }
        .stat-value { font-size: 24px; font-weight: bold; margin-top: 8px; }
        .machine-list { display: flex; flex-direction: column; gap: 12px; }
        .machine-card { background: white; padding: 16px; border-radius: 8px; box-shadow: 0 1px 3px rgba(0,0,0,0.1); border-left: 6px solid #ccc; }
        .border-normal { border-left-color: #28a745; }
        .border-warning { border-left-color: #ffc107; }
        .border-error { border-left-color: #dc3545; }
        .border-offline { border-left-color: #6c757d; }
        .machine-header { display: flex; justify-content: space-between; align-items: center; margin-bottom: 8px; font-weight: bold; }
        .machine-ip { color: #666; font-size: 0.9em; font-weight: normal; }
        .machine-time { color: #999; font-size: 0.8em; font-weight: normal; }
        .details { font-size: 0.9em; color: #444; margin-top: 8px; }
        .detail-item { margin-bottom: 4px; }
    </style>
</head>
<body>
    <div class="header">
        <h1>局域网监控看板</h1>
        <div style="color: #666; font-size: 0.9em;">最后更新: $CurrentTime</div>
    </div>
    <div class="stats">
        <div class="stat-card bg-normal">正常<div class="stat-value">$NormalCount</div></div>
        <div class="stat-card bg-warning">预警<div class="stat-value">$WarningCount</div></div>
        <div class="stat-card bg-error">告警<div class="stat-value">$ErrorCount</div></div>
        <div class="stat-card bg-offline">离线<div class="stat-value">$OfflineCount</div></div>
    </div>
    <div class="machine-list">
        $MachineHtml
    </div>
</body>
</html>
"@

# 确保输出目录存在
$OutputDir = Split-Path -Parent $OutputHtml
if ($OutputDir -and -not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
}

# 写入 HTML 文件 (使用 UTF8 无 BOM 编码)
[System.IO.File]::WriteAllText($OutputHtml, $HtmlContent, (New-Object System.Text.UTF8Encoding $False))
Write-Host "看板已生成: $OutputHtml"

# 可选：上传到远端 Linux
if ($UploadToRemote) {
    $HostIp = $Config.remote_linux_host
    $User = $Config.remote_linux_user
    $Dir = $Config.remote_linux_dir
    $Key = $Config.remote_linux_key
    
    $ScpArgs = @("-q", "-o", "StrictHostKeyChecking=no")
    if ($Key) {
        $ScpArgs += "-i", $Key
    }
    $ScpArgs += $OutputHtml
    $ScpArgs += "$User@${HostIp}:$Dir"
    
    Write-Host "正在上传到远端 Linux 服务器..."
    & scp $ScpArgs
    if ($LASTEXITCODE -ne 0) {
        Write-Host "上传失败，退出码: $LASTEXITCODE"
    } else {
        Write-Host "上传成功!"
    }
}
