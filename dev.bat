@echo off
setlocal ENABLEDELAYEDEXPANSION

REM 设置环境变量（仅当前会话）
set DB_HOST=127.0.0.1
set DB_PORT=3306
set DB_USER=jxcnewcursord
set DB_PASS=t2sCJnfhZDkhLi7C
set DB_NAME=jxcnewcursord
set HTTP_ADDR=:8080

echo === 1) 数据库迁移 ===
pushd jxc-golang
go mod tidy
go run ./cmd/migrate
if errorlevel 1 (
  echo migrate failed
  popd
  exit /b 1
)

echo === 2) 启动后端（后台）===
taskkill /F /IM server.exe >NUL 2>&1
go build ./cmd/server
start "jxc-server" server.exe
popd

echo === 3) 等待后端健康 ===
set RETRIES=20
set COUNT=0
:HEALTH
curl -s http://localhost:8080/healthz >NUL 2>&1 && goto HEALTH_OK
set /a COUNT+=1
if %COUNT% GEQ %RETRIES% (
  echo backend not healthy
  exit /b 1
)
timeout /t 2 >NUL
goto HEALTH
:HEALTH_OK
echo backend ok

echo === 4) 启动前端预览 ===
pushd jxc-electron-vite-antd-tsx
npm install --no-fund --no-audit --legacy-peer-deps
npm run start
popd

endlocal

