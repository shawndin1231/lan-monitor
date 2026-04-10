# 局域网轻量监控系统 V1（Agent + Center）

> 关键词：Windows 原生、PowerShell + BAT、共享目录上报、静态 HTML 看板、任务计划定时执行  
> 适用场景：局域网现场多台 Windows 机器的**网络/磁盘/进程/日志**巡检与集中展示

---

## 1. 系统概览

本项目采用轻量闭环架构：

1) **Agent（每台被监控机器）**  
- 读取 `agent/config.json`  
- 执行检查：网络 / 磁盘 / 进程 / 日志  
- 输出统一 JSON（`{machine}.json`）到共享目录

2) **Center（汇总机/中心机）**  
- 读取共享目录下所有 `*.json`  
- 基于 `heartbeat_timeout_minutes` 判定离线  
- 生成静态看板 `jiankong.html`（支持移动端、自动刷新）  
- 可选：通过 `scp` 上传到远端 Linux 目录

---

## 2. 目录结构

```text
agent/
  agent.ps1               # 采集与上报脚本
  config.json             # Agent 配置
  install-agent.bat       # 安装任务计划（默认每 5 分钟）
  uninstall-agent.bat     # 卸载任务计划
  start-agent.bat         # 手动执行一次（便于验证）

center/
  center.ps1              # 聚合与看板生成脚本
  config.json             # Center 配置
  install-center.bat      # 安装任务计划（默认每 1 分钟）
  uninstall-center.bat    # 卸载任务计划
  start-center.bat        # 手动执行一次（便于验证）
```

---

## 3. 环境要求

- Windows 10/11 或 Windows Server（支持 PowerShell 5+）
- 共享目录（SMB）可用：Center 机器可读；Agent 机器可写
- 如启用上传到 Linux：需要 `scp` 可用（Windows OpenSSH Client 或 Git for Windows 等）

> 编码约定：脚本/配置/HTML 统一 **UTF-8**；写文件使用 **UTF-8 无 BOM**，避免乱码。

---

## 4. 快速开始（最短验收路径）

### 4.1 配置共享目录（建议先做）

在 Center 机器准备一个共享目录（示例）：
- `\\10.241.6.235\agent`

并确保：
- Agent 机器对该共享目录具备写权限（至少创建/覆盖 json 文件）
- Center 机器对该共享目录具备读权限

### 4.2 在 Agent 机器上：配置并手动执行一次

1) 编辑 `agent/config.json`（见下方配置说明）  
2) 双击执行 `agent/start-agent.bat`  
3) 到共享目录确认出现或更新：`{machine_name}.json`

### 4.3 在 Center 机器上：配置并手动执行一次

1) 编辑 `center/config.json`（见下方配置说明）  
2) 双击执行 `center/start-center.bat`  
3) 打开 `output_html` 指定路径下生成的 `jiankong.html`

---

## 5. 定时运行（Windows 任务计划）

### 5.1 Agent 定时任务

- 安装：`agent/install-agent.bat`  
  - 任务名：`LANMonitorAgent`
  - 默认频率：每 5 分钟执行一次（SYSTEM 账户）
- 卸载：`agent/uninstall-agent.bat`

### 5.2 Center 定时任务

- 安装：`center/install-center.bat`  
  - 任务名：`LanMonitorCenter`
  - 默认频率：每 1 分钟执行一次（SYSTEM 账户）
- 卸载：`center/uninstall-center.bat`

> 注意：安装/卸载任务计划通常需要**管理员权限**。

---

## 6. 配置说明

### 6.1 Agent：`agent/config.json`

> 必填：`share_path`  
> `machine_name` 为空时，会默认使用本机 `COMPUTERNAME`。

字段说明：
- `machine_name`：机器名（可空）
- `share_path`：共享目录路径（UNC 或本地路径均可；推荐 UNC）
- `checks.network.enabled`：是否启用网络检查
- `checks.network.targets`：要 ping 的目标列表（建议填网关 + Center IP）
- `checks.disk.enabled`：是否启用磁盘检查
- `checks.disk.drives`：盘符列表（例如 `["C:", "D:"]`）
- `checks.disk.min_free_gb`：最小剩余 GB 阈值
- `checks.disk.min_free_percent`：最小剩余百分比阈值
- `checks.process.enabled`：是否启用进程检查
- `checks.process.names`：进程名列表（**注意：这里传给 `Get-Process -Name`，不需要 `.exe` 后缀**；例如 `DMSTB`）
- `checks.log.enabled`：是否启用日志检查
- `checks.log.files[]`：日志文件检查项数组
  - `path`：日志**文件**路径（当前实现按文件检查；如需目录通配 `*.txt`，建议自行扩展脚本逻辑）
  - `max_age_minutes`：文件最后修改时间最大允许“陈旧”分钟数
  - `error_keywords`：检查日志尾部（默认最后 100 行）是否包含关键字

示例（按需修改）：
```json
{
  "machine_name": "",
  "share_path": "\\\\10.241.6.235\\agent",
  "checks": {
    "network": { "enabled": true, "targets": ["10.241.6.1", "10.241.6.235"] },
    "disk": { "enabled": true, "drives": ["C:", "I:"], "min_free_gb": 10, "min_free_percent": 10 },
    "process": { "enabled": true, "names": ["DMSTB"] },
    "log": {
      "enabled": true,
      "files": [
        {
          "path": "I:\\DMSTB\\9001DMSTBnew\\latest.txt",
          "max_age_minutes": 60,
          "error_keywords": ["Exception", "Error"]
        }
      ]
    }
  }
}
```

### 6.2 Center：`center/config.json`

字段说明：
- `shared_dir`：共享目录在 Center 侧的访问路径（可填 UNC 或映射盘；也可填本地目录）
- `heartbeat_timeout_minutes`：离线判定阈值（当前时间 - 上报 `timestamp`）
- `output_html`：看板输出路径（生成 `jiankong.html`）
- `refresh_interval_seconds`：HTML 自动刷新间隔（写入 `<meta http-equiv="refresh">`）
- `upload_to_remote`：是否上传到远端 Linux
- `remote_linux_host/user/dir/key`：scp 上传参数（启用上传时必填）

示例（按需修改）：
```json
{
  "shared_dir": "\\\\10.241.6.235\\agent",
  "heartbeat_timeout_minutes": 5,
  "output_html": "D:\\workspace\\clean-file\\center\\jiankong.html",
  "upload_to_remote": false,
  "remote_linux_host": "192.168.1.200",
  "remote_linux_user": "root",
  "remote_linux_dir": "/var/www/html/monitor",
  "remote_linux_key": "C:\\Users\\Administrator\\.ssh\\id_rsa",
  "refresh_interval_seconds": 60
}
```

---

## 7. 输出数据格式（Agent 上报 JSON）

Agent 输出文件名：`{machine_name}.json`  
核心字段：
- `machine_name`
- `ip_address`
- `timestamp`：ISO 时间字符串（例：`2026-04-10T10:20:30+08:00`）
- `status_summary`：当前实现为 `正常` / `告警`
- `checks[]`：每个模块一条
  - `module`：`network` / `disk` / `process` / `log`
  - `status`：`正常` / `告警`
  - `message`：描述信息（便于定位）

---

## 8. 常见问题与排障

1) **共享目录写入失败**  
- 检查 Agent 到共享目录的权限（创建/覆盖文件）  
- 检查路径是否正确（UNC 反斜杠转义）  

2) **看板显示离线，但机器实际在线**  
- 检查机器时间是否同步  
- 检查 `heartbeat_timeout_minutes` 是否过小  
- 检查 Agent 是否确实在更新 json（文件修改时间是否变化）

3) **进程一直报“未运行”**  
- `config.json` 的 `process.names` 不要写 `.exe`，例如写 `DMSTB` 而不是 `DMSTB.exe`

4) **日志检查误报/漏报**  
- 当前实现按“日志文件路径”检查，不支持目录通配；可将脚本扩展为“检查目录最新文件”或“按通配符匹配最新更新时间”

---

## 9. 安全与使用建议

- 共享目录权限建议“最小化”：仅允许必要的写入/读取
- 若启用 Linux 上传，SSH 私钥文件注意权限与保管，不要硬编码泄露到公共仓库

