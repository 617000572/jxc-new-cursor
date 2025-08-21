# 迁移执行器（Go）

## 环境变量
- DB_HOST（默认 127.0.0.1）
- DB_PORT（默认 3306）
- DB_USER
- DB_PASS
- DB_NAME
- MIGRATIONS_DIR（默认 `../../docs/DB/迁移`）

可使用 `.env`：
```
DB_HOST=127.0.0.1
DB_PORT=3306
DB_USER=jxcnewcursord
DB_PASS=t2sCJnfhZDkhLi7C
DB_NAME=jxcnewcursord
```

## 运行
```
cd jxc-golang
go mod tidy
go run ./cmd/migrate
```

## 说明
- 执行顺序按文件名排序（建议 `001_*.sql` 递增）
- SQL 使用 `multiStatements=true`，支持单文件多语句
