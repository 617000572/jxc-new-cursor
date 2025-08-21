# 项目综述与快速开始

本项目定位为：中小企业级进销存（采购/销售/库存/财务对接/报表）内核，支持多仓、多单位、批次/序列号、审批与审计，并可扩展至自动仓与行业包（商超/医药/电子等）。

## 边界
- 不内置总账，提供标准凭证接口（分录模板）。
- 生产范围为基础组装/拆解，不含复杂排产。

## 核心流程
- SO（销售订单）→ SD（发运指令）→ WT（仓库任务）→ DN（出库/发货）→ 过账（AR/AP）→ RMA（退换修）
- 采购与入库、调拨、盘点、报损/报溢与成本移动平均。

## 如何本地跑起来（示例）
1. 准备环境变量：参考项目根目录 `config.example.yaml` 与 `docs/配置说明.md`。
2. 启动服务：按语言/框架在仓库根目录运行本地启动脚本（示例：`make dev` 或 `go run ./...`）。
3. 打开 API 文档：`docs/API/openapi.yaml`（可加载到 Postman/Apifox）。

## 一键脚本入口（Windows PowerShell）
- 文档构建：`pwsh ./docs/build.ps1`
- 文档校验：`pwsh ./docs/verify.ps1`

## 单一真相源
- API：以 `docs/API/openapi.yaml` 为准，示例请求从其生成或引用。
- 数据库：以 `docs/DB/迁移/` 为准，`表字典.md` 与 `ER.mmd` 可由脚本生成/渲染。

## 幂等等与过账说明（摘录）
- 幂等等：非 GET 接口使用 `Idempotency-Key` 去重，服务端表 `http_idem` 唯一键保障；重复键返回 409。
- 过账（DN→Posting）：对指定 `dn_id` 在单事务中循环扣减库存并写入 `posting_entry`，最后标记 `dn_header.posted_flag=1`；失败回滚。
- 扣减实现策略：默认使用 Go 事务实现；如需使用存储过程可设置环境变量 `USE_SP=true`。
  - `USE_SP=false`（默认）：Go 侧实现 SELECT ... FOR UPDATE + 乐观锁（version）+ 写入 `inventory_ledger`。
  - `USE_SP=true`：调用 `sp_inventory_deduct`，行为等价（内含乐观锁/幂等等）。

## 贡献与协作
- 提交 PR 前请阅读 `docs/TESTING.md` 与 `docs/代码规范（见仓库规范）`，并在 PR 模板中勾选“文档同步”项。
- 重要：按 `docs/ARCH/落地必做清单.md` 推进，PR 中对照清单勾选本次覆盖项。

## 快速配置与启动（Windows PowerShell）
1) 配置环境变量（可临时设置）：
```
$env:DB_HOST="127.0.0.1"; $env:DB_PORT="3306"; $env:DB_USER="jxcnewcursord"; $env:DB_PASS="t2sCJnfhZDkhLi7C"; $env:DB_NAME="jxcnewcursord"
```
2) 执行数据库迁移：
```
cd jxc-golang
go mod tidy
go run ./cmd/migrate
```
3)（可选）写入基础种子数据（使用 MySQL 客户端执行）：
```
SOURCE docs/DB/种子/001_seed_core.sql;
```
4) 启动最小服务：
```
go run ./cmd/server
```
如需切换为存储过程实现（可选）：
```
$env:USE_SP="true"
```
5) 验证接口：
- 健康：GET http://localhost:8080/healthz
- 库存：GET http://localhost:8080/v1/inventory?sku_id=1&warehouse_id=1
- 参考 `docs/API/示例请求.postman.json` 导入 Postman 后按顺序调用 SO→SD→WT→DN→postings→RMA

6) （可选）启动前端预览（Electron + React + Ant Design，只读库存页）：
```
cd ../jxc-electron-vite-antd-tsx
npm install
npm run start
```
前端会调用 `GET http://localhost:8080/v1/inventory`，当前支持按 `sku_id`、`warehouse_id` 过滤；扩展筛选/分页/CSV 导出将后续迭代提供。

### 前端 OpenAPI SDK（生成与使用）
- 生成命令（已集成）：
```
cd jxc-electron-vite-antd-tsx
npm install --no-fund --no-audit --legacy-peer-deps
npx openapi-typescript-codegen --input ../docs/API/openapi.yaml --output src/renderer/src/sdk --client axios --useOptions --name JxcApi
```
- 生成结果：`src/renderer/src/sdk/`（含 `services/DefaultService.ts`）。
- 使用示例（React 端调用库存接口）：
```ts
import { DefaultService, OpenAPI } from './sdk'

OpenAPI.BASE = 'http://localhost:8080'
const resp = await DefaultService.getV1Inventory({ skuId: '1', warehouseId: '1' })
```

## 一键启动（推荐）
```
pwsh ./dev.ps1
```
脚本行为：设置数据库环境变量 → 运行迁移 → 后台启动后端 → 健康检查 → 启动前端预览。

## CI（API 契约串测）
- 工作流：`.github/workflows/api-contract.yml`
  - 启动 MySQL 服务 → Go 迁移 → 启动服务 → Newman 跑集合
  - 失败时可在 Artifacts 下载 `/tmp/server.log` 排查
  - 使用 `actions/setup-go` 缓存加速
  - 同步生成前端 OpenAPI SDK 并做前端类型检查


