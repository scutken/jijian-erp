/**
 * 一键按顺序初始化 Supabase 数据库：建表 -> 种子数据 -> 演示级 RLS -> 编号 RPC。
 * 需要环境变量 SBP_TOKEN（sbp_ 开头）和 SUPABASE_REF（项目 ref）。
 * 可选：SKIP_SEED=1 跳过种子数据。
 */
import { readFile } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const token = process.env.SBP_TOKEN;
const ref = process.env.SUPABASE_REF;
if (!token || !ref) {
  console.error('缺少 SBP_TOKEN 或 SUPABASE_REF');
  console.error('示例: SBP_TOKEN=sbp_xxx SUPABASE_REF=your_ref node scripts/setup-db.mjs');
  process.exit(1);
}

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const steps = [
  'sql/01_schema.sql',
  ...(process.env.SKIP_SEED === '1' ? [] : ['sql/02_seed.sql']),
  'sql/03_rls_demo.sql',
  'sql/04_autonumber.sql',
];

for (const rel of steps) {
  const sql = await readFile(join(root, rel), 'utf8');
  console.log(`执行 ${rel}（${sql.length} 字符）...`);
  const res = await fetch(`https://api.supabase.com/v1/projects/${ref}/database/query`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ query: sql }),
  });
  const body = await res.text();
  if (!res.ok) {
    console.error(`失败 ${rel}: HTTP ${res.status}\n${body}`);
    process.exit(1);
  }
  console.log(`  完成 (${res.status})`);
}

console.log('\n数据库初始化完成。下一步可运行 scripts/bootstrap-env.mjs 生成 .env 并执行 scripts/verify.mjs 自检。');
