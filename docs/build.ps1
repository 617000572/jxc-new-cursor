param()
Write-Host "[build] 渲染 Mermaid 与导出集合"

# 渲染 Mermaid (需要 mmdc 或者容器化渲染工具)
if (Test-Path ./DB/ER.mmd) {
  Write-Host "渲染 ER.mmd -> ER.png (如已安装 mmdc)"
  try { mmdc -i ./DB/ER.mmd -o ./DB/ER.png } catch { Write-Host "mmdc 未安装，跳过" }
}
if (Test-Path ./ARCH/模块关系图.mmd) {
  Write-Host "渲染 模块关系图 -> 模块关系图.png"
  try { mmdc -i ./ARCH/模块关系图.mmd -o ./ARCH/模块关系图.png } catch { Write-Host "mmdc 未安装，跳过" }
}

Write-Host "[build] 完成"

