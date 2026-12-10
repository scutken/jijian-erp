-- ============================================================
-- 演示用 RLS：给 5 张表开启 RLS 并为视图设 security_invoker
-- 适用于前端/外部用 Publishable key 直接读写的演示场景。
-- 生产环境别这么干：按业务角色写细粒度策略。
-- ============================================================

alter table public.categories  enable row level security;
alter table public.products    enable row level security;
alter table public.customers   enable row level security;
alter table public.orders      enable row level security;
alter table public.order_items enable row level security;

-- demo 策略：anon / authenticated 全表读写
do $$
declare
  t text;
begin
  foreach t in array array['categories','products','customers','orders','order_items']
  loop
    execute format('drop policy if exists %I on public.%I', 'demo_all_' || t, t);
    execute format(
      'create policy %I on public.%I for all to anon, authenticated using (true) with check (true)',
      'demo_all_' || t, t
    );
  end loop;
end;
$$;

-- 撤销默认权限后重新授予（pgbouncer / PostgREST 用 anon 角色访问）
grant select, insert, update, delete on
  public.categories, public.products, public.customers, public.orders, public.order_items
to anon, authenticated;

grant select on public.v_order_summary to anon, authenticated;

-- PostgreSQL 15+：让视图按调用方权限校验 RLS，消除 Supabase Security Advisor 视图告警
alter view public.v_order_summary set (security_invoker = true);
