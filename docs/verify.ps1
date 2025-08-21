param()
Write-Host "[verify] 开始文档与契约校验"

$ErrorActionPreference = "Stop"

function Test-Path-OrFail($p) {
  if (-not (Test-Path $p)) { throw "缺失文件: $p" }
}

# 读取 AI manifest
$manifestPath = "./ai/manifest.yaml"
Test-Path-OrFail $manifestPath
Write-Host "[verify] manifest 存在: $manifestPath"

# 基础路径存在性检查（粗略，详细由 CI 完成）
$paths = @(
  "./API/openapi.yaml",
  "./API/示例请求.postman.json",
  "./API/错误码.md",
  "./DB/ER.mmd",
  "./ARCH/模块关系图.mmd",
  "./ARCH/事件规范.md",
  "./ARCH/安全模型.md",
  "./ARCH/观测性.md",
  "./ARCH/通用型进销存设计方案.md",
  "./CHANGELOG.md",
  "./README.md",
  "./运行手册.md",
  "./配置说明.md",
  "./代码规范.md",
  "./发布流程.md"
)

foreach ($p in $paths) { Test-Path-OrFail $p }

# OpenAPI 语法粗校验（若安装了 swagger-cli）
try {
  swagger-cli validate ./API/openapi.yaml | Write-Host
} catch {
  Write-Host "swagger-cli 未安装或校验失败：$_"
}

Write-Host "[verify] 完成"

