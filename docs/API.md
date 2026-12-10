# 极简 ERP 开放接口文档

版本 v1 · 2026-11-27

面向集成方。所有接口由 Supabase（PostgREST）自动生成，协议为标准 HTTPS + JSON，无需 SDK。

---

## 1. 概述

| 项 | 值 |
|---|---|
| Base URL | `https://<project-ref>.supabase.co/rest/v1` |
| 协议 | HTTPS / REST / JSON (UTF-8) |
| 认证 | 请求头 `apikey: <sb_publishable_...>` |
| 限流 | 免费套餐有连接数与带宽限制，演示场景无压力 |
| 时区 | `timestamptz` 字段为 UTC；`date` 字段无时区 |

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

## 3. 通用约定

### 3.1 过滤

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

### 3.2 排序

```
GET /orders?order=order_date.desc,total_amount.desc
```

按关联表的字段排序也支持，但**排序字段必须同时出现在 `select` 里**，否则返回 400（`PGRST100`）：

```
GET /order_items?select=*,orders(order_no,order_date)&order=orders(order_date).desc
```

`order=orders.order_date.desc` 这种点号写法不合法。

### 3.3 分页

```
GET /orders?limit=20&offset=0
```

总数需要显式请求，响应头 `Content-Range: 0-19/137` 的斜杠后即总数：

```
Prefer: count=exact
```

### 3.4 字段选择

```
GET /products?select=sku,name,price
```

不传 `select` 返回全部字段。`select=*` 与省略等价。

### 3.5 关联查询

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

### 3.6 写入

| 操作 | 方法 | 说明 |
|---|---|---|
| 新增 | `POST /表名` | Body 为对象或对象数组（批量） |
| 更新 | `PATCH /表名?id=eq.<uuid>` | 只改传入的字段 |
| 删除 | `DELETE /表名?id=eq.<uuid>` | 物理删除 |
| Upsert | `POST /表名` + `Prefer: resolution=merge-duplicates` | 按唯一键冲突则更新 |

写操作默认不返回数据。需要回显加：

```
Prefer: return=representation
```

### 3.7 错误格式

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

## 4. 数据对象

### 4.1 categories 产品分类

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | uuid | 否 | 主键，服务端生成 |
| `name` | text | 是 | 分类名 |
| `parent_id` | uuid | 否 | 上级分类，NULL 为一级 |
| `sort_no` | integer | 否 | 排序号，默认 0 |
| `code` | text | 否 | 分类代号，用于 SKU 前缀（E/O/R/P/S），见 5.8 |
| `created_at` | timestamptz | 否 | 创建时间，默认 now() |

### 4.2 products 产品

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

### 4.3 customers 客户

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

### 4.4 orders 订单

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

### 4.5 order_items 订单明细

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | uuid | 否 | 主键 |
| `order_id` | uuid | 是 | 订单 ID，外键，级联删除 |
| `product_id` | uuid | 是 | 产品 ID，外键 |
| `quantity` | numeric(12,2) | 是 | 数量，>0 |
| `unit_price` | numeric(12,2) | 是 | 成交单价，≥0 |
| `amount` | numeric(14,2) | — | **只读生成列**，`quantity * unit_price` |

约束：同一订单内同一产品只允许一行（唯一键 `order_id + product_id`）。要拆行先合并数量。

### 4.6 v_order_summary 订单汇总视图（只读）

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

---

## 5. 典型场景

### 5.1 拉取订单列表（带客户名和金额）

```bash
curl "$BASE/v_order_summary?select=order_no,order_date,customer_name,status,item_count,total_amount&order=order_date.desc&limit=20" \
  -H "apikey: $KEY"
```

### 5.2 按客户查订单

```bash
curl "$BASE/orders?customer_id=eq.<customer_uuid>&status=neq.cancelled&select=order_no,order_date,total_amount" \
  -H "apikey: $KEY"
```

### 5.3 创建一张订单（两步）

订单号可以调 5.8 的 `next_order_no` 取建议值，也可以按业务规则自行编码。

先插订单头，拿回 `id`：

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

再批量插明细，总额自动回写：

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

> 两步不是原子操作。集成方应保证失败时清理订单头，或改造成数据库函数一次性提交（可按需提供）。

### 5.4 修改订单状态

```bash
curl -X PATCH "$BASE/orders?order_no=eq.SO-20261127-011" \
  -H "apikey: $KEY" \
  -H "Content-Type: application/json" \
  -H "Prefer: return=representation" \
  -d '{"status":"confirmed"}'
```

### 5.5 删除明细后总额自动重算

```bash
curl -X DELETE "$BASE/order_items?id=eq.<item_uuid>" \
  -H "apikey: $KEY"
```

之后查 `orders.total_amount` 已同步更新。

### 5.6 产品库存更新（相对增减）

PostgREST 不支持 `stock = stock - 1` 这类表达式，需先读后写，或调用数据库函数。可参考下面这个（示例，当前库中尚未创建）：

```sql
-- 推荐：建一个库存调整函数，一次往返且并发安全
create or replace function public.adjust_stock(p_sku text, p_delta numeric)
returns numeric language sql as $$
  update public.products set stock = stock + p_delta
   where sku = p_sku
  returning stock;
$$;
```

调用：`POST /rest/v1/rpc/adjust_stock`，Body `{"p_sku":"SKU-E-001","p_delta":-5}`。

### 5.7 分页遍历全量

```bash
curl "$BASE/products?select=sku,name&order=sku.asc&limit=100&offset=0" ...
# 下一页 offset=100
```

### 5.8 获取建议编号

订单号、客户编码、产品 SKU 都可以让服务端生成建议值，前端展示后仍允许用户修改：

| 接口 | 返回示例 | 说明 |
|---|---|---|
| `POST /rpc/next_order_no` | `"SO-20261127-001"` | 按当天已有订单的最大序号 +1 |
| `POST /rpc/next_customer_code` | `"C-1009"` | 全表 `C-*` 最大号 +1 |
| `POST /rpc/next_product_sku` | `"SKU-E-004"` | 按分类代号分组递增，分类代号见 `categories.code` |

请求体：

```bash
curl -X POST "$BASE/rpc/next_product_sku" \
  -H "apikey: $KEY" \
  -H "Content-Type: application/json" \
  -d '{"p_category_id":"<category_uuid>"}'
```

`next_product_sku` 的 `p_category_id` 可传 `null`，此时前缀退回 `SKU-X-`。

> 这三个函数只做查询，不占号。并发调用可能返回同一个值，插入时靠唯一键（`order_no` / `code` / `sku`）兜底，冲突后重新取一次即可。

---

## 6. 注意事项

1. `orders.total_amount` 与 `order_items.amount` 是派生字段，写入时忽略即可，传了也会被覆盖。
2. 删除订单会级联删除明细；删除客户/产品会被外键拦截，必须先处理关联数据。
3. 金额统一 `numeric`，请求里用数字或字符串都可以，不要用浮点精度依赖。
4. `uuid` 字段必须是小写标准格式，PostgREST 不会自动纠正。
5. 当前已启用演示级 RLS（`anon` 全表放行，`v_order_summary` 为 `security_invoker`）。若对外开放生产数据，请按业务角色替换为细粒度策略。
6. 单次 `POST` 数组建议不超过 1000 行；更大批量请分批。
