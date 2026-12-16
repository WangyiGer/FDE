/**
 * activate-restored.cjs — 把 openclaw backup 归档中的资产"激活"到目标用户目录
 *
 * 背景：OpenClaw 的 backup 归档结构是
 *   <name>/manifest.json
 *   <name>/payload/<platform>/<绝对路径分段...>
 *   例如 payload/windows/C/Users/WYG/.openclaw/openclaw.json
 *        payload/windows/E/FDE/workspace-main/AGENTS.md
 * 直接解压出来的路径不是真实路径，需要按"平台 + 绝对路径"还原，并支持根路径重映射
 * （例如源机 D:\FDE-data\root 在目标机要落到 D:\WangyiGer\FDE）。
 *
 * 用法：
 *   node activate-restored.cjs --staging <解压目录> --root-map "D:\FDE-data\root=D:\WangyiGer\FDE" [--dry-run] [--force] [--report <json>]
 *   node activate-restored.cjs --archive <tar.gz> --staging <目录> [...]   # 自动 tar -xzf
 *
 * 退出码：0 成功（无冲突/错误）；1 有冲突或错误；2 参数错误
 */
'use strict';

const fs = require('fs');
const path = require('path');
const os = require('os');
const { execFileSync } = require('child_process');

function parseArgs(argv) {
  const out = { dryRun: false, force: false, rootMap: [], staging: '', archive: '', report: '' };
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--dry-run') out.dryRun = true;
    else if (a === '--force') out.force = true;
    else if (a === '--staging') out.staging = argv[++i] || '';
    else if (a === '--archive') out.archive = argv[++i] || '';
    else if (a === '--root-map') out.rootMap.push(argv[++i] || '');
    else if (a === '--report') out.report = argv[++i] || '';
    else if (a === '-h' || a === '--help') out.help = true;
  }
  return out;
}

function usage() {
  console.log('用法: node activate-restored.cjs --staging <dir> [--archive <tar.gz>] [--root-map "FROM=TO"]... [--dry-run] [--force] [--report <file>]');
}

function parseRootMaps(list) {
  return list.filter(Boolean).map((s) => {
    const idx = s.indexOf('=');
    if (idx <= 0) throw new Error('--root-map 需要 FROM=TO 形式: ' + s);
    return { from: s.slice(0, idx), to: s.slice(idx + 1) };
  });
}

function applyRootMap(absPath, maps) {
  for (const m of maps) {
    // Windows 路径比较忽略大小写
    const norm = process.platform === 'win32' ? (p) => p.toLowerCase() : (p) => p;
    if (norm(absPath).startsWith(norm(m.from))) {
      return m.to + absPath.slice(m.from.length);
    }
  }
  return absPath;
}

/** 把 payload 下的相对路径还原成绝对路径 */
function relToAbsolute(rel) {
  const parts = rel.split(/[\\/]+/).filter(Boolean);
  if (parts.length < 2) return null;
  const platform = parts.shift().toLowerCase();
  if (platform === 'windows') {
    const drive = parts.shift();
    if (!/^[a-zA-Z]$/.test(drive)) return null;
    return drive.toUpperCase() + ':\\' + parts.join('\\');
  }
  if (platform === 'linux' || platform === 'darwin' || platform === 'macos') {
    return '/' + parts.join('/');
  }
  // 未知平台：按当前平台猜，Linux 当根路径，Windows 当盘符
  if (process.platform === 'win32') {
    const drive = parts[0];
    if (!/^[a-zA-Z]$/.test(drive)) return null;
    parts.shift();
    return drive.toUpperCase() + ':\\' + parts.join('\\');
  }
  return '/' + parts.join('/');
}

function walk(dir, base = dir, acc = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) walk(full, base, acc);
    else if (entry.isFile()) acc.push(path.relative(base, full));
  }
  return acc;
}

function findPayloadRoot(staging) {
  // 归档解压后顶层多一层 <name>/payload
  if (fs.existsSync(path.join(staging, 'payload'))) return path.join(staging, 'payload');
  const subs = fs.readdirSync(staging, { withFileTypes: true }).filter((e) => e.isDirectory());
  for (const s of subs) {
    const p = path.join(staging, s.name, 'payload');
    if (fs.existsSync(p)) return p;
  }
  return null;
}

function statSafe(p) {
  try { return fs.statSync(p); } catch { return null; }
}

function sameContent(a, b) {
  const sa = statSafe(a);
  const sb = statSafe(b);
  if (!sa || !sb) return false;
  if (sa.size !== sb.size) return false;
  const crypto = require('crypto');
  const h = (p) => crypto.createHash('sha1').update(fs.readFileSync(p)).digest('hex');
  try { return h(a) === h(b); } catch { return false; }
}

function main() {
  const args = parseArgs(process.argv);
  if (args.help) return usage(), process.exit(0);
  if (!args.staging) return usage(), process.exit(2);

  if (args.archive) {
    if (!fs.existsSync(args.archive)) {
      console.error('归档不存在: ' + args.archive);
      return process.exit(2);
    }
    fs.mkdirSync(args.staging, { recursive: true });
    console.log('[extract] ' + args.archive + ' -> ' + args.staging);
    try {
      execFileSync('tar', ['-xzf', args.archive, '-C', args.staging], { stdio: 'inherit' });
    } catch (e) {
      console.error('解压失败（需要系统 tar）: ' + e.message);
      return process.exit(1);
    }
  }
  if (!fs.existsSync(args.staging)) {
    console.error('staging 目录不存在: ' + args.staging);
    return process.exit(2);
  }

  const maps = parseRootMaps(args.rootMap);
  const payload = findPayloadRoot(args.staging);
  if (!payload) {
    console.error('在 staging 中没有找到 payload/ 目录，可能不是 openclaw backup 归档');
    return process.exit(1);
  }

  const rels = walk(payload);
  const report = {
    generatedAt: new Date().toISOString(),
    staging: args.staging,
    payload,
    dryRun: args.dryRun,
    force: args.force,
    rootMaps: maps,
    planned: rels.length,
    copied: 0,
    unchanged: 0,
    conflicts: [],
    errors: [],
    targets: {},
  };

  console.log('[plan] payload 内 ' + rels.length + ' 个文件，rootMap=' + JSON.stringify(maps));

  for (const rel of rels) {
    const abs = relToAbsolute(rel);
    if (!abs) {
      report.errors.push({ rel, reason: '无法还原绝对路径' });
      continue;
    }
    const target = applyRootMap(abs, maps);
    const src = path.join(payload, rel);
    const tgt = process.platform === 'win32' ? path.resolve(target) : target;

    const sStat = statSafe(src);
    const tStat = statSafe(tgt);
    if (tStat && !args.force) {
      if (sameContent(src, tgt)) {
        report.unchanged++;
      } else {
        report.conflicts.push({ target: tgt, srcSize: sStat.size, tgtSize: tStat.size });
      }
      continue;
    }
    if (args.dryRun) {
      report.copied++;
      report.targets[tgt] = 'planned';
      continue;
    }
    try {
      fs.mkdirSync(path.dirname(tgt), { recursive: true });
      fs.copyFileSync(src, tgt);
      try { fs.chmodSync(tgt, sStat.mode & 0o777); } catch {}
      report.copied++;
      report.targets[tgt] = 'copied';
    } catch (e) {
      report.errors.push({ target: tgt, reason: e.message });
    }
  }

  const summary = {
    planned: report.planned,
    copied: report.copied,
    unchanged: report.unchanged,
    conflicts: report.conflicts.length,
    errors: report.errors.length,
    dryRun: args.dryRun,
  };
  console.log('[summary] ' + JSON.stringify(summary));
  if (report.conflicts.length) {
    console.log('[conflicts] 目标已存在且内容不同，默认不覆盖（加 --force 才覆盖）：');
    for (const c of report.conflicts.slice(0, 20)) console.log('  - ' + c.target + ' (src ' + c.srcSize + 'B / tgt ' + c.tgtSize + 'B)');
  }
  if (report.errors.length) {
    console.log('[errors]');
    for (const e of report.errors.slice(0, 20)) console.log('  - ' + (e.target || e.rel) + ' :: ' + e.reason);
  }

  if (args.report) {
    fs.mkdirSync(path.dirname(args.report), { recursive: true });
    fs.writeFileSync(args.report, JSON.stringify(report, null, 2), 'utf8');
    console.log('[report] ' + args.report);
  }

  process.exit(report.errors.length || (!args.force && report.conflicts.length) ? 1 : 0);
}

main();
