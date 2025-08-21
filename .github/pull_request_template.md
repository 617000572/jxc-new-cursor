## 变更说明

### 影响范围
- [ ] API 契约（openapi.yaml）
- [ ] 数据库（迁移/表字典/ER）
- [ ] 架构/事件/安全/观测性文档

### 文档同步核对
- [ ] 更新了 `docs/API/openapi.yaml` 与示例请求
- [ ] 若变更 DB：更新 `docs/DB/迁移/` 并同步 `表字典.md` 与 `ER.mmd`
- [ ] 若变更事件：更新 `docs/ARCH/事件规范.md`
- [ ] 若有重要决策：新增/更新 `docs/ADR/`
 - [ ] 对照 `docs/ARCH/落地必做清单.md`：已勾选本次涉及的必做项并说明未完成项安排

### 校验
- [ ] 已执行 `pwsh ./docs/verify.ps1` 通过

