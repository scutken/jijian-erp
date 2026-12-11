# 极简 ERP（jijian-erp）

基于 **Supabase（PostgreSQL + PostgREST）** 的 5 表极简 ERP：纯静态零构建单页管理台 + 完整开放 REST 接口文档（支持网页阅读、MD Raw 与一键下载），适合快速搭建或作为系统集成对接演示基座。

- 在线页面（GitHub Pages）：<https://scutken.github.io/jijian-erp/>
- 网页接口文档：<https://scutken.github.io/jijian-erp/docs.html>
- 接口文档 Raw：<https://scutken.github.io/jijian-erp/API.md>

> 本仓库不包含任何预设后端地址或密钥。打开页面后填入你自己的 Supabase Project URL 与 Publishable key（`sb_publishable_...`）即可连接，配置仅保存在你本地浏览器的 `localStorage`。

---

## 数据模型

```text
categories ──< products ──< order_items >── orders >── customers
```

| 表 / 视图 | 作用 | 关键点 |
|---|---|---|
| `categories` | 产品分类 | `parent_id` 自关联，支持两级；`code` 决定产品 SKU 前缀 |
| `products` | 产品 | `sku` 唯一；`stock` 直接挂产品，不做库存流水 |
| `customers` | 客户 | `code` 唯一；`level` 限 A/B/C |
| `orders` | 订单头 | `order_no` 唯一；`total_amount` 由触发器自动维护，手填无效 |
| `order_items` | 订单明细 | `amount` 为数据库生成列；同订单同产品只允许一行 |
| `v_order_summary` | 订单汇总视图 | 订单头 + 客户信息 + 明细行数与数量和，已设 `security_invoker` |

> 5 张业务表均包含 `updated_at`（最后修改时间），由数据库 `BEFORE UPDATE` 触发器自动刷新（明细变动重算总额时同步刷新订单 `updated_at`）；`sql/01_schema.sql` 幂等可重复执行，老库重跑即可平滑补齐该字段与触发器。

---

## 快速自建（二次构建指南）

### 1. 创建 Supabase 项目

在 [Supabase Dashboard](https://supabase.com/dashboard) 新建一个免费项目（PostgreSQL 15+），记下：
- **Project Ref**（项目地址 `https://<project-ref>.supabase.co` 中的 `<project-ref>`）
- **Publishable key**（`Project Settings → API Keys` 中以 `sb_publishable_` 开头的公钥）

### 2. 初始化数据库（二选一）

**方式 A：在 Supabase 控制台 SQL Editor 手动执行**

按顺序打开以下 SQL 文件并依次运行：
1. [`sql/01_schema.sql`](sql/01_schema.sql) — 建表、触发器、汇总视图
2. [`sql/02_seed.sql`](sql/02_seed.sql) — 演示种子数据（可选，可重复执行）
3. [`sql/03_rls_demo.sql`](sql/03_rls_demo.sql) — 开启演示级 RLS 并设置视图 `security_invoker`
4. [`sql/04_autonumber.sql`](sql/04_autonumber.sql) — 订单号 / 客户编码 / SKU 建议取号 RPC

**方式 B：用命令行一键初始化（需 Node.js 20+）**

在 [Supabase Account Tokens](https://supabase.com/dashboard/account/tokens) 生成个人访问令牌（`sbp_` 开头），执行：

```bash
# Linux / macOS
SBP_TOKEN=sbp_xxx SUPABASE_REF=<your-project-ref> node scripts/setup-db.mjs
```

```powershell
# PowerShell
$env:SBP_TOKEN='sbp_xxx'; $env:SUPABASE_REF='<your-project-ref>'
node scripts/setup-db.mjs
```

### 3. 连接管理页

直接打开在线版 <https://scutken.github.io/jijian-erp/>，或在本地启动预览服务：

```powershell
node scripts/serve.mjs ui 4173
# 浏览器打开 http://127.0.0.1:4173
```

填入你的 Project URL 和 Publishable key（`sb_publishable_...`）点击连接即可使用。

### 4. 本地 API 自检（可选）

```powershell
cp .env.example .env
# 编辑 .env 填入 SUPABASE_URL 和 SUPABASE_PUBLISHABLE_KEY（或用 scripts/bootstrap-env.mjs 自动写入）
node --env-file=.env scripts/verify.mjs
```

---

## 部署你自己的静态站点

仓库已内置静态构建脚本 [`scripts/build-dist.mjs`](scripts/build-dist.mjs)（输出 `dist/`，含 `index.html`、`docs.html`、`API.md`、`openapi.yaml`）：

- **GitHub Pages**：Fork 本仓库 → 在 `Settings → Pages` 将 Source 设为 **GitHub Actions**，推送到 `main` 分支后自动由 [`.github/workflows/pages.yml`](.github/workflows/pages.yml) 构建发布。
- **任意静态托管（Cloudflare Pages / EdgeOne Pages / Netlify 等）**：运行 `node scripts/build-dist.mjs`，将 `dist/` 作为静态发布目录上传即可。

---

## 目录结构

```text
sql/
  01_schema.sql          建表 + 触发器 + 视图
  02_seed.sql            幂等种子数据
  03_rls_demo.sql        演示级 RLS + 视图 security_invoker
  04_autonumber.sql      自动取号 RPC 函数
ui/
  index.html             管理台（单文件、零依赖、无构建）
  docs.html              Markdown 接口文档阅读页
  README.md              数据台设计说明
docs/
  API.md                 开放 REST 接口文档（单一数据源）
  openapi.yaml           OpenAPI 3.0 规范，可导入 Postman / Apifox
scripts/
  setup-db.mjs           一键按顺序执行 4 个 SQL 初始化数据库
  apply.mjs              通过 Management API 执行单个 SQL 文件
  bootstrap-env.mjs      从 Management API 拉取 Publishable key 写入 .env
  verify.mjs             验证 5 张表、视图与订单汇总
  serve.mjs              本地静态预览服务器（含 /docs、/API.md）
  build-dist.mjs         组装纯静态发布目录 dist/
```

---

## 开放接口概览

所有接口挂在 `https://<your-project-ref>.supabase.co/rest/v1` 下，共 **9 个路径**（完整端点明细、查询语法、字段说明与调用示例见 [`docs/API.md`](docs/API.md)，导入 [`docs/openapi.yaml`](docs/openapi.yaml) 可直接生成 Postman / Apifox 集合）：

| 路径 | 类型 | 支持方法 | 说明 |
|---|---|---|---|
| `/categories` | 数据表 | `GET` / `POST` / `PATCH` / `DELETE` | 产品分类 CRUD |
| `/products` | 数据表 | `GET` / `POST` / `PATCH` / `DELETE` | 产品 CRUD |
| `/customers` | 数据表 | `GET` / `POST` / `PATCH` / `DELETE` | 客户 CRUD |
| `/orders` | 数据表 | `GET` / `POST` / `PATCH` / `DELETE` | 订单头 CRUD |
| `/order_items` | 数据表 | `GET` / `POST` / `PATCH` / `DELETE` | 订单明细 CRUD |
| `/v_order_summary` | 只读视图 | `GET` | 订单汇总列表（不支持写入） |
| `/rpc/next_order_no` | RPC 函数 | `POST` | 获取建议订单号 |
| `/rpc/next_customer_code` | RPC 函数 | `POST` | 获取建议客户编码 |
| `/rpc/next_product_sku` | RPC 函数 | `POST` | 按分类获取建议 SKU |

最小调用示例：

```bash
BASE=https://<your-project-ref>.supabase.co/rest/v1
KEY=<sb_publishable_...>

curl "$BASE/v_order_summary?select=order_no,customer_name,status,total_amount&order=order_date.desc&limit=10" \
  -H "apikey: $KEY"
```

---

## 注意事项

- `.env`、`dist/`、`.edgeone/` 均在 `.gitignore` 中排除，切勿提交个人密钥。
- 本项目使用新版 **Publishable key（`sb_publishable_...`）**，仅需传 `apikey` 请求头，无需也不应传 `Authorization: Bearer`。
- `sql/03_rls_demo.sql` 为演示放行策略（`anon` / `authenticated` 全表读写）。若用于真实生产数据，请开启 Supabase Auth 并按业务角色替换为细粒度 RLS 策略，或增加服务端代理使用 Secret key。
- 金额字段统一使用 `numeric`，避免浮点误差。
