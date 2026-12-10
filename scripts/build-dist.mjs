/**
 * 组装可直接部署到 EdgeOne Pages 等纯静态托管平台的 dist/ 目录。
 * 只包含前端页面和公开接口文档，不含任何 .env 或脚本。
 */
import { copyFile, mkdir, rm, stat, writeFile } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const dist = join(root, 'dist');

await rm(dist, { recursive: true, force: true });
await mkdir(dist, { recursive: true });

const files = [
  ['ui/index.html', 'index.html'],
  ['ui/docs.html', 'docs.html'],
  ['docs/API.md', 'API.md'],
  ['docs/openapi.yaml', 'openapi.yaml'],
];

for (const [srcRel, dstRel] of files) {
  const src = join(root, srcRel);
  const dst = join(dist, dstRel);
  await copyFile(src, dst);
  const info = await stat(dst);
  console.log(`  ${dstRel.padEnd(14)} <- ${srcRel} (${info.size} 字节)`);
}

await writeFile(join(dist, '.nojekyll'), '', 'utf8');
console.log(`\n已生成静态目录: ${dist}`);
