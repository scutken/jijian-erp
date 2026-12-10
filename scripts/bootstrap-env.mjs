/**
 * 从 Management API 取项目 Publishable key，写入 .env（不打印密钥本体）。
 * 需要 SBP_TOKEN 和 SUPABASE_REF。
 */
import { writeFile } from 'node:fs/promises';

const token = process.env.SBP_TOKEN;
const ref = process.env.SUPABASE_REF;
if (!token || !ref) {
  console.error('缺少 SBP_TOKEN 或 SUPABASE_REF');
  process.exit(1);
}

const res = await fetch(`https://api.supabase.com/v1/projects/${ref}/api-keys?reveal=true`, {
  headers: { Authorization: `Bearer ${token}` },
});
if (!res.ok) {
  console.error(`HTTP ${res.status}\n${await res.text()}`);
  process.exit(1);
}

const keys = await res.json();
const publishable =
  keys.find((k) => k.type === 'publishable' && k.api_key)?.api_key ||
  keys.find((k) => typeof k.api_key === 'string' && k.api_key.startsWith('sb_publishable_'))?.api_key;

if (!publishable) {
  console.error('返回里找不到 Publishable key（sb_publishable_...），请先在控制台 Project Settings → API Keys 中确认已启用');
  process.exit(1);
}

const url = `https://${ref}.supabase.co`;
const content = [
  '# 由 scripts/bootstrap-env.mjs 生成，勿提交',
  `SUPABASE_URL=${url}`,
  `SUPABASE_PUBLISHABLE_KEY=${publishable}`,
  '',
].join('\n');

await writeFile('.env', content, 'utf8');
console.log(`已写入 .env`);
console.log(`  URL:         ${url}`);
console.log(`  publishable: ${publishable.slice(0, 18)}... (${publishable.length} 字节)`);
