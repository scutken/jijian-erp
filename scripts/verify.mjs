/**
 * 验证 Supabase 项目里 ERP 表和种子数据是否就绪。
 * 用法: node --env-file=.env scripts/verify.mjs
 */

const base = (process.env.SUPABASE_URL || '').replace(/\/+$/, '');
const key =
  process.env.SUPABASE_PUBLISHABLE_KEY ||
  process.env.SUPABASE_ANON_KEY ||
  process.env.SUPABASE_SECRET_KEY ||
  process.env.SUPABASE_SERVICE_ROLE_KEY ||
  '';

if (!base || !key) {
  console.error('缺少 SUPABASE_URL 或 SUPABASE_PUBLISHABLE_KEY，先复制 .env.example 为 .env 并填好');
  process.exit(1);
}

// 新版 sb_publishable_ 不是 JWT，只传 apikey；旧版三段式 JWT 需同时带 Authorization
const headers = { apikey: key };
if (!key.startsWith('sb_') && key.split('.').length === 3) {
  headers.Authorization = `Bearer ${key}`;
}

/** 取表行数：PostgREST 的精确计数放在 content-range 里 */
async function countRows(table) {
  const res = await fetch(`${base}/rest/v1/${table}?select=id&limit=1`, {
    headers: { ...headers, Prefer: 'count=exact' },
  });
  if (!res.ok) {
    throw new Error(`${table}: HTTP ${res.status} ${await res.text()}`);
  }
  const range = res.headers.get('content-range') || '0-0/0';
  return Number(range.split('/')[1] || 0);
}

async function getJson(path) {
  const res = await fetch(`${base}/rest/v1/${path}`, { headers });
  if (!res.ok) throw new Error(`HTTP ${res.status} ${await res.text()}`);
  return res.json();
}

const tables = [
  ['categories', '产品分类'],
  ['products', '产品'],
  ['customers', '客户'],
  ['orders', '订单'],
  ['order_items', '订单明细'],
];

console.log(`\n目标项目: ${base}\n`);

let failed = false;
console.log('表行数');
for (const [table, label] of tables) {
  try {
    const n = await countRows(table);
    console.log(`  ${label.padEnd(6, '　')} ${table.padEnd(12)} ${n}`);
  } catch (err) {
    failed = true;
    console.log(`  ${table}: 失败 -> ${err.message}`);
  }
}

try {
  const summary = await getJson(
    'v_order_summary?select=order_no,order_date,customer_name,status,item_count,total_amount&order=order_date.desc&limit=5'
  );
  console.log('\n最新 5 张订单（视图 v_order_summary）');
  for (const o of summary) {
    console.log(
      `  ${o.order_date}  ${o.order_no}  ${o.customer_name}  ` +
        `${o.status}  ${o.item_count} 行  ¥${Number(o.total_amount).toFixed(2)}`
    );
  }

  const detail = await getJson(
    'orders?select=order_no,total_amount,order_items(quantity,unit_price,amount,products(name,sku))' +
      '&order_no=eq.SO-20261101-001'
  );
  console.log('\n订单明细校验 SO-20261101-001');
  for (const item of detail[0]?.order_items ?? []) {
    console.log(
      `  ${item.products.sku}  ${item.products.name}  ` +
        `${item.quantity} x ¥${item.unit_price} = ¥${item.amount}`
    );
  }
  console.log(`  订单总额: ¥${Number(detail[0]?.total_amount).toFixed(2)}`);
} catch (err) {
  failed = true;
  console.log(`\n查询失败: ${err.message}`);
}

console.log(failed ? '\n结果: 有问题，看上面的报错\n' : '\n结果: 全部通过\n');
process.exit(failed ? 1 : 0);
