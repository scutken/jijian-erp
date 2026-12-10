/**
 * 用 Supabase Management API 在远端库执行一段 SQL。
 * 需要环境变量 SBP_TOKEN（sbp_ 开头）和 SUPABASE_REF（项目 ref）。
 * 用法: node --env-file=.env scripts/apply.mjs sql/01_schema.sql
 */
import { readFile } from 'node:fs/promises';
import { resolve } from 'node:path';

const token = process.env.SBP_TOKEN;
const ref = process.env.SUPABASE_REF;
const file = process.argv[2];

if (!token || !ref || !file) {
  console.error('用法: SBP_TOKEN=... SUPABASE_REF=... node scripts/apply.mjs <file.sql>');
  process.exit(1);
}

const sql = await readFile(resolve(file), 'utf8');
console.log(`执行 ${file}（${sql.length} 字符）...`);

const res = await fetch(
  `https://api.supabase.com/v1/projects/${ref}/database/query`,
  {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ query: sql }),
  }
);

const body = await res.text();
if (!res.ok) {
  console.error(`失败 HTTP ${res.status}\n${body}`);
  process.exit(1);
}
console.log(`成功 HTTP ${res.status}`);
if (body && body !== 'null' && body.length < 2000) console.log(body);
