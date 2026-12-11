-- ============================================================
-- 极简 ERP 表结构
-- 对象：产品分类 / 产品 / 客户 / 订单 / 订单明细
-- 目标库：Supabase (PostgreSQL 15+)
-- 幂等：可重复执行
-- ============================================================

create extension if not exists pgcrypto;

-- ------------------------------------------------------------
-- 1. 产品分类
-- parent_id 自关联，支持两级分类；暂不做无限层级，够用就好
-- ------------------------------------------------------------
create table if not exists public.categories (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  parent_id  uuid references public.categories(id) on delete set null,
  sort_no    integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_categories_parent on public.categories(parent_id);

-- ------------------------------------------------------------
-- 2. 产品
-- stock 直接挂产品上：极简模型不做多仓/流水，够 demo 用
-- ------------------------------------------------------------
create table if not exists public.products (
  id          uuid primary key default gen_random_uuid(),
  sku         text not null unique,
  name        text not null,
  category_id uuid references public.categories(id) on delete set null,
  unit        text not null default '件',
  price       numeric(12,2) not null default 0 check (price >= 0),   -- 售价
  cost        numeric(12,2) not null default 0 check (cost >= 0),    -- 成本价
  stock       numeric(12,2) not null default 0,                      -- 当前库存
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index if not exists idx_products_category on public.products(category_id);
create index if not exists idx_products_name on public.products using gin (to_tsvector('simple', name));

-- ------------------------------------------------------------
-- 3. 客户
-- ------------------------------------------------------------
create table if not exists public.customers (
  id         uuid primary key default gen_random_uuid(),
  code       text not null unique,
  name       text not null,
  contact    text,
  phone      text,
  email      text,
  address    text,
  level      text not null default 'C' check (level in ('A','B','C')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ------------------------------------------------------------
-- 4. 订单
-- total_amount 由明细触发器维护，不手填，避免前后不一致
-- ------------------------------------------------------------
create table if not exists public.orders (
  id           uuid primary key default gen_random_uuid(),
  order_no     text not null unique,
  customer_id  uuid not null references public.customers(id),
  order_date   date not null default current_date,
  status       text not null default 'draft'
               check (status in ('draft','confirmed','shipped','completed','cancelled')),
  total_amount numeric(14,2) not null default 0 check (total_amount >= 0),
  remark       text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create index if not exists idx_orders_customer on public.orders(customer_id);
create index if not exists idx_orders_date on public.orders(order_date desc);

-- ------------------------------------------------------------
-- 5. 订单明细
-- amount 是生成列，改数量/单价自动重算；
-- 同一订单内同一产品只允许一行，要拆行先合并数量
-- ------------------------------------------------------------
create table if not exists public.order_items (
  id         uuid primary key default gen_random_uuid(),
  order_id   uuid not null references public.orders(id) on delete cascade,
  product_id uuid not null references public.products(id),
  quantity   numeric(12,2) not null check (quantity > 0),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  amount     numeric(14,2) generated always as (quantity * unit_price) stored,
  updated_at timestamptz not null default now(),
  unique (order_id, product_id)
);

create index if not exists idx_order_items_order on public.order_items(order_id);
create index if not exists idx_order_items_product on public.order_items(product_id);

-- ------------------------------------------------------------
-- 6. 触发器：自动维护 5 张表的 updated_at（兼容已有库平滑升级）
-- ------------------------------------------------------------
alter table public.categories  add column if not exists updated_at timestamptz;
alter table public.products    add column if not exists updated_at timestamptz;
alter table public.customers   add column if not exists updated_at timestamptz;
alter table public.orders      add column if not exists updated_at timestamptz;
alter table public.order_items add column if not exists updated_at timestamptz;

update public.categories  set updated_at = coalesce(created_at, now()) where updated_at is null;
update public.products    set updated_at = coalesce(created_at, now()) where updated_at is null;
update public.customers   set updated_at = coalesce(created_at, now()) where updated_at is null;
update public.orders      set updated_at = coalesce(created_at, now()) where updated_at is null;
update public.order_items set updated_at = now()                       where updated_at is null;

alter table public.categories  alter column updated_at set default now(), alter column updated_at set not null;
alter table public.products    alter column updated_at set default now(), alter column updated_at set not null;
alter table public.customers   alter column updated_at set default now(), alter column updated_at set not null;
alter table public.orders      alter column updated_at set default now(), alter column updated_at set not null;
alter table public.order_items alter column updated_at set default now(), alter column updated_at set not null;

create index if not exists idx_categories_updated_at  on public.categories(updated_at desc);
create index if not exists idx_products_updated_at    on public.products(updated_at desc);
create index if not exists idx_customers_updated_at   on public.customers(updated_at desc);
create index if not exists idx_orders_updated_at      on public.orders(updated_at desc);
create index if not exists idx_order_items_updated_at on public.order_items(updated_at desc);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_categories_updated_at on public.categories;
create trigger trg_categories_updated_at
before update on public.categories
for each row execute function public.set_updated_at();

drop trigger if exists trg_products_updated_at on public.products;
create trigger trg_products_updated_at
before update on public.products
for each row execute function public.set_updated_at();

drop trigger if exists trg_customers_updated_at on public.customers;
create trigger trg_customers_updated_at
before update on public.customers
for each row execute function public.set_updated_at();

drop trigger if exists trg_orders_updated_at on public.orders;
create trigger trg_orders_updated_at
before update on public.orders
for each row execute function public.set_updated_at();

drop trigger if exists trg_order_items_updated_at on public.order_items;
create trigger trg_order_items_updated_at
before update on public.order_items
for each row execute function public.set_updated_at();

-- ------------------------------------------------------------
-- 7. 触发器：明细变动后重算订单总额（同时触发 orders.updated_at 刷新）
-- ------------------------------------------------------------
create or replace function public.recalc_order_total()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order_id uuid;
begin
  -- DELETE 时 NEW 未赋值，必须分开取，否则访问 NEW.order_id 会直接报错
  if tg_op = 'DELETE' then
    v_order_id := old.order_id;
  else
    v_order_id := new.order_id;
  end if;

  update public.orders o
     set total_amount = coalesce(
           (select sum(oi.amount) from public.order_items oi where oi.order_id = v_order_id),
           0
         )
   where o.id = v_order_id;

  -- 万一明细被改挂到别的订单，旧订单也要重算
  if tg_op = 'UPDATE' and old.order_id is distinct from new.order_id then
    update public.orders o
       set total_amount = coalesce(
             (select sum(oi.amount) from public.order_items oi where oi.order_id = old.order_id),
             0
           )
     where o.id = old.order_id;
  end if;

  return null;
end;
$$;

drop trigger if exists trg_order_items_total on public.order_items;
create trigger trg_order_items_total
after insert or update or delete on public.order_items
for each row execute function public.recalc_order_total();

-- ------------------------------------------------------------
-- 8. 常用视图：订单头 + 客户名 + 行数
-- 前端列表页直接读它，省一次 join
-- ------------------------------------------------------------
create or replace view public.v_order_summary as
select
  o.id,
  o.order_no,
  o.order_date,
  o.status,
  o.total_amount,
  o.remark,
  c.id            as customer_id,
  c.code          as customer_code,
  c.name          as customer_name,
  count(oi.id)    as item_count,
  coalesce(sum(oi.quantity), 0) as total_qty,
  o.updated_at
from public.orders o
join public.customers c on c.id = o.customer_id
left join public.order_items oi on oi.order_id = o.id
group by o.id, o.order_no, o.order_date, o.status, o.total_amount, o.remark,
         c.id, c.code, c.name, o.updated_at;
