param(
  [string]$BaseUrl = "http://localhost:8080"
)

Write-Host "[newman] baseUrl = $BaseUrl"

$env:NEWMAN_BASE_URL = $BaseUrl

if (-not (Get-Command npx -ErrorAction SilentlyContinue)) {
  Write-Host "npx 未安装，请先安装 Node.js/npm 或在 CI 中使用"
  exit 1
}

npx --yes newman run ./docs/API/示例请求.postman.json -e ./docs/API/postman-env.json --reporters cli


