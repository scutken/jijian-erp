-- ============================================================
-- 业务编号自动生成
-- 订单号 SO-YYYYMMDD-NNN / 客户编码 C-NNNN / 产品 SKU SKU-<分类>-NNN
-- 通过 Supabase RPC 调用，前端只取建议值，用户仍可手改
-- 幂等：可重复执行
-- ============================================================

-- 1. 分类加代号，SKU 前缀靠它
alter table public.categories add column if not exists code text;

update public.categories
   set code = v.code
  from (values
    ('电子产品', 'E'),
    ('办公用品', 'O'),
    ('原材料',   'R'),
    ('包装材料', 'P'),
    ('备品备件', 'S')
  ) as v(name, code)
 where public.categories.name = v.name
   and public.categories.code is null;

-- 2. 订单号：按当天的最大序号递增
create or replace function public.next_order_no()
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_day text := to_char(current_date, 'YYYYMMDD');
  v_n   integer;
begin
  select coalesce(max(substring(order_no from '-([0-9]+)$')::integer), 0) + 1
    into v_n
    from public.orders
   where order_no like 'SO-' || v_day || '-%';

  return 'SO-' || v_day || '-' || lpad(v_n::text, 3, '0');
end;
$$;

-- 3. 客户编码：C-1001 起，取全表最大号 +1
create or replace function public.next_customer_code()
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_n bigint;
begin
  select coalesce(max(substring(code from '^C-([0-9]+)$')::bigint), 1000) + 1
    into v_n
    from public.customers
   where code ~ '^C-[0-9]+$';

  return 'C-' || lpad(v_n::text, 4, '0');
end;
$$;

-- 4. SKU：按分类代号分组递增；分类没配代号时退回 X
create or replace function public.next_product_sku(p_category_id uuid default null)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_prefix text;
  v_n      integer;
begin
  select code into v_prefix from public.categories where id = p_category_id;
  v_prefix := coalesce(nullif(v_prefix, ''), 'X');

  select coalesce(max(substring(sku from '-([0-9]+)$')::integer), 0) + 1
    into v_n
    from public.products
   where sku ~ ('^SKU-' || v_prefix || '-[0-9]+$');

  return 'SKU-' || v_prefix || '-' || lpad(v_n::text, 3, '0');
end;
$$;

-- 5. 允许前端角色调用
grant execute on function public.next_order_no() to anon, authenticated;
grant execute on function public.next_customer_code() to anon, authenticated;
grant execute on function public.next_product_sku(uuid) to anon, authenticated;
