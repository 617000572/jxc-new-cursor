param(
    [string]$DbHost = "127.0.0.1",
    [string]$DbPort = "3306",
    [string]$DbUser = "jxcnewcursord",
    [string]$DbPass = "t2sCJnfhZDkhLi7C",
    [string]$DbName = "jxcnewcursord",
    [string]$HttpAddr = ":8080"
)

$ErrorActionPreference = 'Stop'

Write-Host "[1/4] 设定环境变量"
$env:DB_HOST=$DbHost; $env:DB_PORT=$DbPort; $env:DB_USER=$DbUser; $env:DB_PASS=$DbPass; $env:DB_NAME=$DbName; $env:HTTP_ADDR=$HttpAddr

Write-Host "[2/4] 执行数据库迁移"
Push-Location jxc-golang
go run ./cmd/migrate

Write-Host "[3/4] 启动后端服务（后台）"
Start-Job { 
    Set-Location "$using:PWD/jxc-golang"
    $env:DB_HOST=$using:DbHost; $env:DB_PORT=$using:DbPort; $env:DB_USER=$using:DbUser; $env:DB_PASS=$using:DbPass; $env:DB_NAME=$using:DbName; $env:HTTP_ADDR=$using:HttpAddr
    go run ./cmd/server
} | Out-Null

Start-Sleep -Seconds 2
try {
    $resp = Invoke-WebRequest -UseBasicParsing http://localhost:8080/healthz
    Write-Host "后端健康检查: $($resp.StatusCode) $($resp.Content)"
} catch {
    Write-Host "后端健康检查失败: $($_.Exception.Message)" -ForegroundColor Red
}

Write-Host "[4/4] 启动前端预览（Electron）"
Pop-Location
Push-Location jxc-electron-vite-antd-tsx
npm install --no-fund --no-audit --legacy-peer-deps
npm run start
Pop-Location


