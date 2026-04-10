$ErrorActionPreference = "Stop"

# Force UTF-8 encoding
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ConfigFile = Join-Path $ScriptDir "config.json"

if (-Not (Test-Path $ConfigFile)) {
    Write-Error "Configuration file not found: $ConfigFile"
    exit 1
}

$ConfigStr = Get-Content -Path $ConfigFile -Raw -Encoding UTF8
$Config = $ConfigStr | ConvertFrom-Json

# 校验必填字段
if ([string]::IsNullOrWhiteSpace($Config.share_path)) {
    Write-Error "Missing required field in config.json: share_path"
    exit 1
}

$MachineName = $Config.machine_name
if ([string]::IsNullOrWhiteSpace($MachineName)) {
    $MachineName = $env:COMPUTERNAME
}

$IpAddress = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.InterfaceAlias -notmatch "Loopback" } | Select-Object -First 1).IPAddress
if (-not $IpAddress) {
    $IpAddress = "Unknown"
}

$Timestamp = (Get-Date).ToString("yyyy-MM-ddTHH:mm:sszzz")
$StatusSummary = "正常"
$ChecksArray = @()

# -----------------
# 1. 网络检查
# -----------------
if ($Config.checks.network.enabled) {
    try {
        $NetTargets = $Config.checks.network.targets
        $NetPass = $true
        $NetMessages = @()
        foreach ($Target in $NetTargets) {
            if ([string]::IsNullOrWhiteSpace($Target)) { continue }
            $PingResult = Test-Connection -ComputerName $Target -Count 1 -Quiet -ErrorAction SilentlyContinue
            if (-not $PingResult) {
                $NetPass = $false
                $NetMessages += "无法连通: $Target"
            }
        }
        
        $Status = if ($NetPass) { "正常" } else { "告警" }
        $Msg = if ($NetPass) { "网络连通性正常" } else { $NetMessages -join "; " }
        
        if (-not $NetPass) { $StatusSummary = "告警" }
        
        $ChecksArray += [PSCustomObject]@{
            module = "network"
            status = $Status
            message = $Msg
        }
    } catch {
        $StatusSummary = "告警"
        $ChecksArray += [PSCustomObject]@{
            module = "network"
            status = "告警"
            message = "检查过程发生异常: $_"
        }
    }
}

# -----------------
# 2. 磁盘检查
# -----------------
if ($Config.checks.disk.enabled) {
    try {
        $Drives = $Config.checks.disk.drives
        $MinFreeGB = $Config.checks.disk.min_free_gb
        $MinFreePercent = $Config.checks.disk.min_free_percent
        
        $DiskPass = $true
        $DiskMessages = @()
        
        $LogicalDisks = Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3"
        foreach ($Drive in $Drives) {
            # Format drive to match Win32_LogicalDisk DeviceID (e.g., "C:")
            $DriveLetter = $Drive.TrimEnd('\')
            $Disk = $LogicalDisks | Where-Object { $_.DeviceID -eq $DriveLetter }
            
            if ($Disk) {
                $FreeGB = [math]::Round($Disk.FreeSpace / 1GB, 2)
                $TotalGB = [math]::Round($Disk.Size / 1GB, 2)
                $FreePercent = [math]::Round(($Disk.FreeSpace / $Disk.Size) * 100, 2)
                
                if ($FreeGB -lt $MinFreeGB -or $FreePercent -lt $MinFreePercent) {
                    $DiskPass = $false
                    $DiskMessages += "磁盘 $DriveLetter 空间不足 (剩余 ${FreeGB}GB, ${FreePercent}%)"
                }
            } else {
                $DiskPass = $false
                $DiskMessages += "未找到磁盘: $DriveLetter"
            }
        }
        
        $Status = if ($DiskPass) { "正常" } else { "告警" }
        $Msg = if ($DiskPass) { "磁盘空间充足" } else { $DiskMessages -join "; " }
        
        if (-not $DiskPass) { $StatusSummary = "告警" }
        
        $ChecksArray += [PSCustomObject]@{
            module = "disk"
            status = $Status
            message = $Msg
        }
    } catch {
        $StatusSummary = "告警"
        $ChecksArray += [PSCustomObject]@{
            module = "disk"
            status = "告警"
            message = "检查过程发生异常: $_"
        }
    }
}

# -----------------
# 3. 进程检查
# -----------------
if ($Config.checks.process.enabled) {
    try {
        $ProcNames = $Config.checks.process.names
        $ProcPass = $true
        $ProcMessages = @()
        
        foreach ($Proc in $ProcNames) {
            if ([string]::IsNullOrWhiteSpace($Proc)) { continue }
            $ProcessExists = Get-Process -Name $Proc -ErrorAction SilentlyContinue
            if (-not $ProcessExists) {
                $ProcPass = $false
                $ProcMessages += "进程未运行: $Proc"
            }
        }
        
        $Status = if ($ProcPass) { "正常" } else { "告警" }
        $Msg = if ($ProcPass) { "所有受监控进程均在运行" } else { $ProcMessages -join "; " }
        
        if (-not $ProcPass) { $StatusSummary = "告警" }
        
        $ChecksArray += [PSCustomObject]@{
            module = "process"
            status = $Status
            message = $Msg
        }
    } catch {
        $StatusSummary = "告警"
        $ChecksArray += [PSCustomObject]@{
            module = "process"
            status = "告警"
            message = "检查过程发生异常: $_"
        }
    }
}

# -----------------
# 4. 日志检查
# -----------------
if ($Config.checks.log.enabled) {
    try {
        $LogFiles = $Config.checks.log.files
        $LogPass = $true
        $LogMessages = @()
        
        foreach ($Log in $LogFiles) {
            $LogPath = $Log.path
            $MaxAge = $Log.max_age_minutes
            $Keywords = $Log.error_keywords
            
            if (-Not (Test-Path $LogPath)) {
                $LogPass = $false
                $LogMessages += "日志文件不存在: $LogPath"
                continue
            }
            
            $FileInfo = Get-Item $LogPath
            $AgeMinutes = (Get-Date) - $FileInfo.LastWriteTime
            
            if ($AgeMinutes.TotalMinutes -gt $MaxAge) {
                $LogPass = $false
                $LogMessages += "日志文件过期 ($LogPath), 最后修改于 $($FileInfo.LastWriteTime)"
            }
            
            # 关键字检查 (仅检查最后 100 行，以提高性能)
            try {
                $TailLines = Get-Content -Path $LogPath -Tail 100 -ErrorAction SilentlyContinue
                if ($TailLines -and $Keywords.Count -gt 0) {
                    foreach ($Kw in $Keywords) {
                        $Match = $TailLines | Select-String -Pattern $Kw -SimpleMatch
                        if ($Match) {
                            $LogPass = $false
                            $LogMessages += "日志包含错误关键字 ($Kw) : $LogPath"
                            break
                        }
                    }
                }
            } catch {
                $LogPass = $false
                $LogMessages += "无法读取日志文件: $LogPath"
            }
        }
        
        $Status = if ($LogPass) { "正常" } else { "告警" }
        $Msg = if ($LogPass) { "日志检查正常" } else { $LogMessages -join "; " }
        
        if (-not $LogPass) { $StatusSummary = "告警" }
        
        $ChecksArray += [PSCustomObject]@{
            module = "log"
            status = $Status
            message = $Msg
        }
    } catch {
        $StatusSummary = "告警"
        $ChecksArray += [PSCustomObject]@{
            module = "log"
            status = "告警"
            message = "检查过程发生异常: $_"
        }
    }
}

# -----------------
# 整合数据与上报
# -----------------
$ReportData = [PSCustomObject]@{
    machine_name = $MachineName
    ip_address = $IpAddress
    timestamp = $Timestamp
    status_summary = $StatusSummary
    checks = $ChecksArray
}

$JsonOutput = $ReportData | ConvertTo-Json -Depth 5 -Compress

$SharePath = $Config.share_path
$OutputFile = Join-Path $SharePath "$MachineName.json"

# 重试机制写入共享目录
$MaxRetries = 3
$RetryDelay = 2
$Success = $false

# 确保存储目录存在
if (-not (Test-Path $SharePath)) {
    try {
        New-Item -ItemType Directory -Path $SharePath -Force | Out-Null
    } catch {
        Write-Warning "无法创建共享目录: $SharePath"
    }
}

for ($i = 1; $i -le $MaxRetries; $i++) {
    try {
        # 使用 UTF8 无 BOM 写入
        [IO.File]::WriteAllText($OutputFile, $JsonOutput, (New-Object System.Text.UTF8Encoding $False))
        $Success = $true
        Write-Output "Successfully wrote status to $OutputFile"
        break
    } catch {
        Write-Warning "Attempt $i failed to write to $OutputFile : $_"
        if ($i -lt $MaxRetries) {
            Start-Sleep -Seconds $RetryDelay
        }
    }
}

if (-not $Success) {
    Write-Error "Failed to write status file to $OutputFile after $MaxRetries attempts."
    exit 1
}

exit 0
