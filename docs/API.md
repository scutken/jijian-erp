# 极简 ERP 开放接口文档

版本 v1 · 2026-12-11

面向集成方。所有接口由 Supabase（PostgREST）自动生成，协议为标准 HTTPS + JSON，无需 SDK。

> 本系统共提供 **9 个接口路径**：5 组业务表 CRUD 接口、1 个只读汇总视图接口、3 个编号建议 RPC 接口（完整清单见第 3 节）。机器可读定义见 `openapi.yaml`（可直接导入 Postman / Apifox）。

---

## 1. 概述

| 项 | 值 |
|---|---|
| Base URL | `https://<project-ref>.supabase.co/rest/v1` |
| 协议 | HTTPS / REST / JSON (UTF-8) |
| 认证 | 请求头 `apikey: <sb_publishable_...>` |
| 限流 | 免费套餐有连接数与带宽限制，演示场景无压力 |
| 时区 | `timestamptz` 字段为 UTC；`date` 字段无时区 |
| 接口规范 | 同目录 `openapi.yaml`（OpenAPI 3.0.3） |

数据对象：产品分类、产品、客户、订单、订单明细。

关系：

```
categories 1 ── n products
customers  1 ── n orders 1 ── n order_items n ── 1 products
```

---

## 2. 认证

每个请求携带项目 Publishable key（`sb_publishable_...`）：

```
apikey: <PUBLISHABLE_KEY>
```

> Publishable key 不是 JWT，**不要**把它放进 `Authorization: Bearer`。只有接入 Supabase Auth 登录态时，才额外传 `Authorization: Bearer <user_jwt>`。

演示环境说明：

| Key | 权限 | 用途 |
|---|---|---|
| `Publishable key`（`sb_publishable_...`） | 映射 Postgres `anon` 角色，已启演示级 RLS（全表放行） | 前端页面、演示工具、开放接口对接 |
| `Secret key`（`sb_secret_...`） | 绕过 RLS，全部权限 | 当前演示项目不需要；仅在启用严格 RLS 且有纯服务端访问需求时使用，禁止下发到客户端 |

> 生产集成必须启用细粒度 RLS 或改用独立后端代理，不要直接把无保护的读写权限暴露到公网客户端。

---

## 3. 接口清单

本节列出当前数据库部署后**全部已提供的对外接口**。所有路径均相对于 Base URL（`https://<project-ref>.supabase.co/rest/v1`）。

> 说明：第 6 节的「典型调用示例」只是基于本节接口的常见组合演示，**不是独立接口列表**；除本节列出的端点外，系统没有其他内置接口。

### 3.1 资源总览

| 路径 | 资源类型 | 中文名 | 支持方法 | 说明 |
|---|---|---|---|---|
| `/categories` | 数据表 | 产品分类 | `GET` / `POST` / `PATCH` / `DELETE` | 完整 CRUD，支持两级自关联 |
| `/products` | 数据表 | 产品 | `GET` / `POST` / `PATCH` / `DELETE` | 完整 CRUD，`sku` 唯一 |
| `/customers` | 数据表 | 客户 | `GET` / `POST` / `PATCH` / `DELETE` | 完整 CRUD，`code` 唯一 |
| `/orders` | 数据表 | 订单 | `GET` / `POST` / `PATCH` / `DELETE` | 完整 CRUD，删除会级联删明细 |
| `/order_items` | 数据表 | 订单明细 | `GET` / `POST` / `PATCH` / `DELETE` | 完整 CRUD，变动自动重算订单总额 |
| `/v_order_summary` | 只读视图 | 订单汇总 | `GET` | 订单头 + 客户信息 + 明细行数与数量和，不支持写入 |
| `/rpc/next_order_no` | RPC 函数 | 建议订单号 | `POST` | 返回当天最大序号 +1 的订单号建议值 |
| `/rpc/next_customer_code` | RPC 函数 | 建议客户编码 | `POST` | 返回全表最大号 +1 的客户编码建议值 |
| `/rpc/next_product_sku` | RPC 函数 | 建议产品 SKU | `POST` | 按分类代号返回最大序号 +1 的 SKU 建议值 |

说明：
- 以上 5 张数据表和 1 个视图同时支持 `HEAD`（配合 `Prefer: count=exact` 仅取总数不拉数据）。
- 以上 5 张数据表的 `POST` 均支持单条对象、对象数组批量新增，以及 `Prefer: resolution=merge-duplicates` Upsert。
- 所有 `GET` / `PATCH` / `DELETE` 均支持第 4 节定义的过滤、排序、分页、字段选择与关联展开语法。

### 3.2 业务表与视图端点明细

#### 产品分类 `/categories`

| 方法 | 路径 | 用途 | 关键说明 |
|---|---|---|---|
| `GET` | `/categories` | 查询分类列表 / 单条 | 支持 `id`、`parent_id`、`code` 等过滤；可自关联 `parent:categories!parent_id(name)` |
| `POST` | `/categories` | 新建分类（单条或批量） | 必填 `name` |
| `PATCH` | `/categories?id=eq.<uuid>` | 更新分类 | 按条件局部更新 |
| `DELETE` | `/categories?id=eq.<uuid>` | 删除分类 | 下级分类 `parent_id` 与产品 `category_id` 自动置空 |

#### 产品 `/products`

| 方法 | 路径 | 用途 | 关键说明 |
|---|---|---|---|
| `GET` | `/products` | 查询产品列表 / 单条 | 支持按 `sku`、`name`、`category_id`、`is_active` 等过滤，可展开 `categories(name)` |
| `POST` | `/products` | 新建产品（单条或批量） | 必填 `sku`、`name`；`sku` 全局唯一 |
| `PATCH` | `/products?id=eq.<uuid>` | 更新产品 | 可按 `id` 或 `sku` 定位，用于改价、调库存、启停等 |
| `DELETE` | `/products?id=eq.<uuid>` | 删除产品 | 已被订单明细引用时会被外键拦截（409 / 422） |

#### 客户 `/customers`

| 方法 | 路径 | 用途 | 关键说明 |
|---|---|---|---|
| `GET` | `/customers` | 查询客户列表 / 单条 | 支持按 `code`、`name`、`level` 等过滤 |
| `POST` | `/customers` | 新建客户（单条或批量） | 必填 `code`、`name`；`code` 全局唯一；`level` 限 `A` / `B` / `C` |
| `PATCH` | `/customers?id=eq.<uuid>` | 更新客户 | 按条件局部更新 |
| `DELETE` | `/customers?id=eq.<uuid>` | 删除客户 | 名下存在订单时会被外键拦截（409 / 422） |

#### 订单 `/orders`

| 方法 | 路径 | 用途 | 关键说明 |
|---|---|---|---|
| `GET` | `/orders` | 查询订单列表 / 详情 | 支持嵌套展开 `customers(...)` 与 `order_items(...,products(...))` |
| `POST` | `/orders` | 新建订单头 | 必填 `order_no`、`customer_id`；`total_amount` 只读由触发器维护 |
| `PATCH` | `/orders?id=eq.<uuid>` | 更新订单 | 可按 `id` 或 `order_no` 定位，如修改 `status`、`remark` |
| `DELETE` | `/orders?id=eq.<uuid>` | 删除订单 | 级联删除该订单下全部 `order_items` |

#### 订单明细 `/order_items`

| 方法 | 路径 | 用途 | 关键说明 |
|---|---|---|---|
| `GET` | `/order_items` | 查询订单明细 | 支持按 `order_id`、`product_id` 过滤，可展开 `orders(...)`、`products(...)` |
| `POST` | `/order_items` | 新增 / 批量新增明细 | 必填 `order_id`、`product_id`、`quantity`、`unit_price`；同订单同产品唯一 |
| `PATCH` | `/order_items?id=eq.<uuid>` | 更新明细 | 改数量或单价后，`amount` 与订单 `total_amount` 自动重算 |
| `DELETE` | `/order_items?id=eq.<uuid>` | 删除明细 | 删除后订单 `total_amount` 自动重算 |

#### 订单汇总视图 `/v_order_summary`（只读）

| 方法 | 路径 | 用途 | 关键说明 |
|---|---|---|---|
| `GET` | `/v_order_summary` | 查询订单汇总列表 | 含客户编码/名称、明细行数、数量和与总额；列表页推荐直查，不支持写入 |

### 3.3 RPC 函数接口（建议编号）

订单号、客户编码、产品 SKU 均支持由服务端生成建议值，前端展示后仍允许用户手改：

| 方法与路径 | 请求 Body | 返回示例 | 说明 |
|---|---|---|---|
| `POST /rpc/next_order_no` | `{}`（可省略） | `"SO-20261127-001"` | 按当天已有订单的最大序号 +1 |
| `POST /rpc/next_customer_code` | `{}`（可省略） | `"C-1009"` | 全表 `C-*` 最大号 +1 |
| `POST /rpc/next_product_sku` | `{"p_category_id": "<uuid>"}` | `"SKU-E-004"` | 按分类代号分组递增，分类代号见 `categories.code` |

调用示例：

```bash
curl -X POST "$BASE/rpc/next_product_sku" \
  -H "apikey: $KEY" \
  -H "Content-Type: application/json" \
  -d '{"p_category_id":"<category_uuid>"}'
```

`next_product_sku` 的 `p_category_id` 可传 `null` 或省略，此时前缀退回 `SKU-X-`。

> 这三个函数只做查询，不占号。并发调用可能返回同一个值，插入时靠唯一键（`order_no` / `code` / `sku`）兜底，冲突后重新取一次即可。

---

## 4. 通用约定

### 4.1 过滤

查询参数形如 `字段=操作符.值`：

| 操作符 | 含义 | 示例 |
|---|---|---|
| `eq` | 等于 | `status=eq.confirmed` |
| `neq` | 不等于 | `status=neq.draft` |
| `gt` / `gte` | 大于 / 大于等于 | `total_amount=gte.10000` |
| `lt` / `lte` | 小于 / 小于等于 | `order_date=lte.2026-11-30` |
| `like` / `ilike` | 模糊（区分 / 不区分大小写） | `name=ilike.*科技*` |
| `in` | 枚举 | `status=in.(draft,confirmed)` |
| `is` | NULL 判断 | `parent_id=is.null` |

多个条件用 `&` 连接，彼此为 AND。同一字段多条件需写成 `or=(...)`：

```
GET /orders?or=(status.eq.draft,status.eq.confirmed)
```

### 4.2 排序

```
GET /orders?order=order_date.desc,total_amount.desc
```

按关联表的字段排序也支持，但**排序字段必须同时出现在 `select` 里**，否则返回 400（`PGRST100`）：

```
GET /order_items?select=*,orders(order_no,order_date)&order=orders(order_date).desc
```

`order=orders.order_date.desc` 这种点号写法不合法。

### 4.3 分页

```
GET /orders?limit=20&offset=0
```

总数需要显式请求，响应头 `Content-Range: 0-19/137` 的斜杠后即总数：

```
Prefer: count=exact
```

### 4.4 字段选择

```
GET /products?select=sku,name,price
```

不传 `select` 返回全部字段。`select=*` 与省略等价。

### 4.5 关联查询

用 `外键表名(字段列表)` 展开一层或多层：

```
GET /orders?select=order_no,total_amount,customers(name,code),order_items(quantity,unit_price,amount,products(name,sku))
```

反向查询（父查子）用子表名；正向（子查父）用父表名。

同一张表被引用多次（自关联、或者订单和明细都指向 products）时必须给别名，格式 `别名:表名!外键列(字段)`：

```
# categories 自关联取上级分类
GET /categories?select=*,parent:categories!parent_id(name)

# 订单同时取客户和明细里的产品
GET /orders?select=order_no,customers(name),order_items(products(name,sku))
```

### 4.6 写入

| 操作 | 方法 | 说明 |
|---|---|---|
| 新增 | `POST /表名` | Body 为对象或对象数组（批量） |
| 更新 | `PATCH /表名?id=eq.<uuid>` | 只改传入的字段（也可按唯一键如 `sku=eq.xxx` 过滤） |
| 删除 | `DELETE /表名?id=eq.<uuid>` | 物理删除 |
| Upsert | `POST /表名` + `Prefer: resolution=merge-duplicates` | 按唯一键冲突则更新 |

写操作默认不返回数据。需要回显加：

```
Prefer: return=representation
```

### 4.7 错误格式

```json
{
  "code": "23503",
  "details": "Key (customer_id)=(...) is not present in table \"customers\".",
  "hint": null,
  "message": "insert or update on table \"orders\" violates foreign key constraint \"orders_customer_id_fkey\""
}
```

| HTTP | 含义 |
|---|---|
| 200 / 201 / 204 | 成功 |
| 400 | 参数或 Body 格式错误 |
| 401 | key 缺失或无效 |
| 404 | 表名或路径不存在 |
| 409 | 唯一键冲突（`code: 23505`） |
| 422 | 数据校验失败（CHECK / 非空 / 外键，`code: 23503/23514/23502`） |

---

## 5. 数据对象与字段说明

### 5.1 categories 产品分类

端点：`/categories` · 支持方法：`GET` / `POST` / `PATCH` / `DELETE`

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | uuid | 否 | 主键，服务端生成 |
| `name` | text | 是 | 分类名 |
| `parent_id` | uuid | 否 | 上级分类，NULL 为一级 |
| `sort_no` | integer | 否 | 排序号，默认 0 |
| `code` | text | 否 | 分类代号，用于 SKU 前缀（E/O/R/P/S），见 3.3 |
| `created_at` | timestamptz | 否 | 创建时间，默认 now() |
| `updated_at` | timestamptz | 否 | **只读**，最后修改时间，更新时由触发器自动刷新 |

### 5.2 products 产品

端点：`/products` · 支持方法：`GET` / `POST` / `PATCH` / `DELETE`

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | uuid | 否 | 主键 |
| `sku` | text | 是 | 唯一编码 |
| `name` | text | 是 | 品名 |
| `category_id` | uuid | 否 | 所属分类 |
| `unit` | text | 否 | 单位，默认「件」 |
| `price` | numeric(12,2) | 否 | 售价，≥0，默认 0 |
| `cost` | numeric(12,2) | 否 | 成本价，≥0，默认 0 |
| `stock` | numeric(12,2) | 否 | 当前库存，默认 0 |
| `is_active` | boolean | 否 | 是否启用，默认 true |
| `created_at` | timestamptz | 否 | 创建时间 |
| `updated_at` | timestamptz | 否 | **只读**，最后修改时间，更新时由触发器自动刷新 |

### 5.3 customers 客户

端点：`/customers` · 支持方法：`GET` / `POST` / `PATCH` / `DELETE`

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | uuid | 否 | 主键 |
| `code` | text | 是 | 唯一客户编码 |
| `name` | text | 是 | 客户名称 |
| `contact` | text | 否 | 联系人 |
| `phone` | text | 否 | 电话 |
| `email` | text | 否 | 邮箱 |
| `address` | text | 否 | 地址 |
| `level` | text | 否 | 等级，`A` / `B` / `C`，默认 `C` |
| `created_at` | timestamptz | 否 | 创建时间 |
| `updated_at` | timestamptz | 否 | **只读**，最后修改时间，更新时由触发器自动刷新 |

### 5.4 orders 订单

端点：`/orders` · 支持方法：`GET` / `POST` / `PATCH` / `DELETE`

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | uuid | 否 | 主键 |
| `order_no` | text | 是 | 唯一订单号 |
| `customer_id` | uuid | 是 | 客户 ID，外键 |
| `order_date` | date | 否 | 下单日期，默认当天 |
| `status` | text | 否 | `draft` / `confirmed` / `shipped` / `completed` / `cancelled`，默认 `draft` |
| `total_amount` | numeric(14,2) | 否 | **只读**，由明细自动汇总，手填会被覆盖 |
| `remark` | text | 否 | 备注 |
| `created_at` | timestamptz | 否 | 创建时间 |
| `updated_at` | timestamptz | 否 | **只读**，最后修改时间，订单或明细变动时自动刷新 |

### 5.5 order_items 订单明细

端点：`/order_items` · 支持方法：`GET` / `POST` / `PATCH` / `DELETE`

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | uuid | 否 | 主键 |
| `order_id` | uuid | 是 | 订单 ID，外键，级联删除 |
| `product_id` | uuid | 是 | 产品 ID，外键 |
| `quantity` | numeric(12,2) | 是 | 数量，>0 |
| `unit_price` | numeric(12,2) | 是 | 成交单价，≥0 |
| `amount` | numeric(14,2) | — | **只读生成列**，`quantity * unit_price` |
| `updated_at` | timestamptz | 否 | **只读**，最后修改时间，更新时由触发器自动刷新 |

约束：同一订单内同一产品只允许一行（唯一键 `order_id + product_id`）。要拆行先合并数量。

### 5.6 v_order_summary 订单汇总视图（只读）

端点：`/v_order_summary` · 支持方法：`GET`

订单头 + 客户名 + 行数，列表页直接读，避免多层 join。

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | uuid | 订单 ID |
| `order_no` | text | 订单号 |
| `order_date` | date | 下单日期 |
| `status` | text | 状态 |
| `total_amount` | numeric | 总额 |
| `remark` | text | 备注 |
| `customer_id` / `customer_code` / `customer_name` | uuid / text / text | 客户信息 |
| `item_count` | bigint | 明细行数 |
| `total_qty` | numeric | 数量和 |
| `updated_at` | timestamptz | 订单最后修改时间 |

---

## 6. 典型调用示例

> 以下示例均基于第 3 节列出的标准接口组合调用，仅用于演示常见业务流程，**不代表系统只提供这些接口**。完整接口清单请查看第 3 节。

### 6.1 拉取订单列表（带客户名和金额）

调用 `GET /v_order_summary`：

```bash
curl "$BASE/v_order_summary?select=order_no,order_date,customer_name,status,item_count,total_amount&order=order_date.desc&limit=20" \
  -H "apikey: $KEY"
```

### 6.2 按客户查订单

调用 `GET /orders`：

```bash
curl "$BASE/orders?customer_id=eq.<customer_uuid>&status=neq.cancelled&select=order_no,order_date,total_amount" \
  -H "apikey: $KEY"
```

### 6.3 创建一张订单（两步）

订单号可先调 3.3 的 `POST /rpc/next_order_no` 取建议值，也可按业务规则自行编码。

先调 `POST /orders` 插订单头，拿回 `id`：

```bash
curl -X POST "$BASE/orders" \
  -H "apikey: $KEY" \
  -H "Content-Type: application/json" \
  -H "Prefer: return=representation" \
  -d '{
    "order_no": "SO-20261127-011",
    "customer_id": "<customer_uuid>",
    "order_date": "2026-11-27",
    "status": "draft",
    "remark": "演示单"
  }'
```

再调 `POST /order_items` 批量插明细，总额自动回写：

```bash
curl -X POST "$BASE/order_items" \
  -H "apikey: $KEY" \
  -H "Content-Type: application/json" \
  -H "Prefer: return=representation" \
  -d '[
    {"order_id":"<order_uuid>","product_id":"<product_uuid_1>","quantity":2,"unit_price":3200.00},
    {"order_id":"<order_uuid>","product_id":"<product_uuid_2>","quantity":10,"unit_price":420.00}
  ]'
```

> 两步不是原子操作。集成方应保证失败时清理订单头，或按需自行新增数据库函数一次性提交。

### 6.4 修改订单状态

调用 `PATCH /orders`：

```bash
curl -X PATCH "$BASE/orders?order_no=eq.SO-20261127-011" \
  -H "apikey: $KEY" \
  -H "Content-Type: application/json" \
  -H "Prefer: return=representation" \
  -d '{"status":"confirmed"}'
```

### 6.5 删除明细后总额自动重算

调用 `DELETE /order_items`：

```bash
curl -X DELETE "$BASE/order_items?id=eq.<item_uuid>" \
  -H "apikey: $KEY"
```

之后查 `orders.total_amount` 已同步更新。

### 6.6 分页遍历全量

调用 `GET /products`：

```bash
curl "$BASE/products?select=sku,name&order=sku.asc&limit=100&offset=0" \
  -H "apikey: $KEY"
# 下一页 offset=100
```

### 6.7 产品库存相对增减（扩展参考，非内置接口）

直接用现有接口调库存时，PostgREST 不支持 `stock = stock - 1` 这类表达式，需先 `GET /products` 再 `PATCH /products`。

如需并发安全的相对增减，可在 Supabase 中**自行扩展**如下数据库函数（**当前默认库中未创建，不属于第 3 节内置接口**）：

```sql
-- 可选扩展：建一个库存调整函数，一次往返且并发安全
create or replace function public.adjust_stock(p_sku text, p_delta numeric)
returns numeric language sql as $$
  update public.products set stock = stock + p_delta
   where sku = p_sku
  returning stock;
$$;
```

创建并授权后即可调用 `POST /rpc/adjust_stock`，Body 为 `{"p_sku":"SKU-E-001","p_delta":-5}`。

---

## 7. 注意事项

1. `orders.total_amount`、`order_items.amount` 与各表的 `updated_at` 均为服务端自动维护的派生/只读字段，写入时忽略即可，传了也会被覆盖。
2. 删除订单会级联删除明细；删除客户/产品会被外键拦截，必须先处理关联数据。
3. 金额统一 `numeric`，请求里用数字或字符串都可以，不要用浮点精度依赖。
4. `uuid` 字段必须是小写标准格式，PostgREST 不会自动纠正。
5. 当前已启用演示级 RLS（`anon` 全表放行，`v_order_summary` 为 `security_invoker`）。若对外开放生产数据，请按业务角色替换为细粒度策略。
6. 单次 `POST` 数组建议不超过 1000 行；更大批量请分批。
