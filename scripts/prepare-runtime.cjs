/**
 * prepare-runtime.cjs — 迁移后重建运行层：ASCII 目录联接 + 系统 Node + gateway 脚本自检
 *
 * 本机踩过的坑都固化在这里：
 *   1) gateway.cmd 里写死了豆包沙箱的 node 路径，计划任务在沙箱外起不来，18789 不监听；
 *   2) openclaw 装在含中文的路径下（D:\软件\...），某些子进程处理不好，需要 ASCII 联接；
 *   3) 计划任务是通过 gateway.vbs -> gateway.cmd 启动的，脚本里必须用系统 Node。
 *
 * 用法：
 *   node prepare-runtime.cjs [--openclaw-dir <pkgDir>] [--link C:\OpenClawApp] [--node <path>] [--fix] [--json]
 *   不带 --fix 时只体检并给出建议，不改任何文件。
 *
 * 退出码：0 正常；1 有问题；2 参数错误
 */
'use strict';

const fs = require('fs');
const path = require('path');
const os = require('os');
const { execFileSync } = require('child_process');

const args = { fix: false, json: false, dir: '', link: 'C:\\OpenClawApp', node: '' };
for (let i = 2; i < process.argv.length; i++) {
  const a = process.argv[i];
  if (a === '--fix') args.fix = true;
  else if (a === '--json') args.json = true;
  else if (a === '--openclaw-dir') args.dir = process.argv[++i] || '';
  else if (a === '--link') args.link = process.argv[++i] || '';
  else if (a === '--node') args.node = process.argv[++i] || '';
  else if (a === '-h' || a === '--help') {
    console.log('用法: node prepare-runtime.cjs [--openclaw-dir <pkgDir>] [--link <dir>] [--node <exe>] [--fix] [--json]');
    process.exit(0);
  }
}

const issues = [];
const actions = [];
const info = {};

function log(msg) {
  if (!args.json) console.log(msg);
}

/** 通过 where openclaw / openclaw.ps1 反查安装目录 */
function locateOpenclawDir() {
  if (args.dir) return args.dir;
  const envDir = process.env.OPENCLAW_DIR;
  if (envDir && fs.existsSync(envDir)) return envDir;
  try {
    const which = process.platform === 'win32'
      ? execFileSync('where.exe', ['openclaw'], { encoding: 'utf8' }).split(/\r?\n/).filter(Boolean)
      : execFileSync('sh', ['-c', 'command -v openclaw'], { encoding: 'utf8' }).trim().split('\n').filter(Boolean);
    for (const p of which) {
      const shim = p.trim();
      const candidates = [
        path.join(path.dirname(shim), 'node_modules', 'openclaw'),
        path.join(path.dirname(shim), '..', 'node_modules', 'openclaw'),
      ];
      for (const c of candidates) {
        if (fs.existsSync(path.join(c, 'package.json'))) return c;
      }
      // 读 shim 内容找 openclaw.mjs
      try {
        const txt = fs.readFileSync(shim, 'utf8');
        const m = txt.match(/([A-Za-z]:\\[^\r\n'"]*node_modules\\openclaw)/i) || txt.match(/([^\s'"]*node_modules[\/\\]openclaw)/);
        if (m) return m[1].replace(/\\\\/g, '\\');
      } catch {}
    }
  } catch {}
  return '';
}

function systemNode() {
  if (args.node) return args.node;
  if (process.env.OPENCLAW_NODE && fs.existsSync(process.env.OPENCLAW_NODE)) return process.env.OPENCLAW_NODE;
  if (process.platform === 'win32') {
    const cands = ['D:\\develop\\Node.js\\node.exe', path.join(process.env.ProgramFiles || 'C:\\Program Files', 'nodejs', 'node.exe')];
    for (const c of cands) if (c && fs.existsSync(c)) return c;
    try {
      return execFileSync('where.exe', ['node'], { encoding: 'utf8' }).split(/\r?\n/).filter(Boolean)[0].trim();
    } catch {}
  }
  return process.execPath;
}

function isJunctionOrSymlink(p) {
  try {
    const st = fs.lstatSync(p);
    return st.isSymbolicLink();
  } catch {
    return false;
  }
}

// ---------- 1. openclaw 包目录 ----------
const pkgDir = locateOpenclawDir();
if (!pkgDir || !fs.existsSync(pkgDir)) {
  issues.push('找不到 openclaw 安装目录，请用 --openclaw-dir 指定');
} else {
  const pkg = JSON.parse(fs.readFileSync(path.join(pkgDir, 'package.json'), 'utf8'));
  info.packageDir = pkgDir;
  info.version = pkg.version;
  log('[1/4] openclaw 包目录: ' + pkgDir + ' (v' + pkg.version + ')');
}

// ---------- 2. ASCII 目录联接 ----------
const linkPath = args.link;
let linkOk = false;
if (fs.existsSync(linkPath)) {
  const real = fs.existsSync(path.join(linkPath, 'package.json'));
  linkOk = real;
  if (!real) issues.push('联接存在但指向无效: ' + linkPath);
  else log('[2/4] 联接就绪: ' + linkPath);
} else {
  if (!pkgDir) {
    issues.push('无法创建联接：未知 openclaw 目录');
  } else if (!args.fix) {
    issues.push('缺少 ASCII 联接 ' + linkPath + '（加 --fix 创建：mklink /J）');
    log('[2/4] 缺少联接（未修复）');
  } else if (process.platform === 'win32') {
    try {
      fs.mkdirSync(linkPath, { recursive: true });
      execFileSync('cmd', ['/c', 'mklink', '/J', linkPath, pkgDir], { stdio: 'pipe' });
      linkOk = true;
      actions.push('创建目录联接 ' + linkPath + ' -> ' + pkgDir);
      log('[2/4] 已创建联接: ' + linkPath + ' -> ' + pkgDir);
    } catch (e) {
      issues.push('创建联接失败: ' + e.message);
    }
  } else {
    try {
      fs.symlinkSync(pkgDir, linkPath);
      linkOk = true;
      actions.push('创建符号链接 ' + linkPath + ' -> ' + pkgDir);
    } catch (e) {
      issues.push('创建符号链接失败: ' + e.message);
    }
  }
}
info.link = linkPath;
info.linkOk = linkOk;

// ---------- 3. 系统 Node ----------
const nodeExe = systemNode();
info.node = nodeExe;
const isSandboxNode = /sandbox_runtime/i.test(String(nodeExe));
if (isSandboxNode) issues.push('当前解析到的 Node 仍是沙箱 Node: ' + nodeExe + '，gateway.cmd 不能用它');
else log('[3/4] 系统 Node: ' + nodeExe);
try {
  const v = execFileSync(nodeExe, ['--version'], { encoding: 'utf8' }).trim();
  info.nodeVersion = v;
  const major = parseInt(String(v).replace(/^v/, '').split('.')[0], 10);
  if (!Number.isNaN(major) && major < 20) issues.push('Node 版本偏低（' + v + '），OpenClaw 要求 ≥20');
} catch (e) {
  issues.push('系统 Node 不可执行: ' + nodeExe + ' :: ' + e.message);
}

// ---------- 4. gateway 启动脚本 ----------
const gatewayCmd = path.join(os.homedir(), '.openclaw', 'gateway.cmd');
const gatewayVbs = path.join(os.homedir(), '.openclaw', 'gateway.vbs');
info.gatewayCmd = gatewayCmd;
if (!fs.existsSync(gatewayCmd)) {
  issues.push('缺少 gateway.cmd，需执行 openclaw gateway install --force');
  log('[4/4] 缺少 gateway.cmd');
} else {
  const raw = fs.readFileSync(gatewayCmd, 'utf8');
  const launchLine = raw.split(/\r?\n/).find((l) => /index\.js|openclaw\.mjs/.test(l)) || '';
  const nodeMatch = launchLine.match(/^\s*"?([^"\s]+node\.exe)"?/i) || launchLine.match(/([^\s"]+node\.exe)/i);
  const usedNode = nodeMatch ? nodeMatch[1] : '(未识别)';
  info.gatewayNode = usedNode;
  info.gatewayLaunchLine = launchLine.trim();

  const usesSandboxNode = /\bsandbox_runtime\b/i.test(raw) || /sandbox_runtime/i.test(String(usedNode));
  const usesNonAsciiPath = /[^\x00-\x7F]/.test(launchLine);

  if (usesSandboxNode) issues.push('gateway.cmd 引用沙箱 Node（' + usedNode + '），沙箱运行时被清理后计划任务会起不来');
  if (usesNonAsciiPath) issues.push('gateway.cmd 启动行含非 ASCII 路径，在 chcp 936 下容易乱码');

  if (args.fix && (usesSandboxNode || usesNonAsciiPath)) {
    if (isSandboxNode) {
      issues.push('无法自动修复：当前进程本身跑在沙箱 Node 上，请用系统 Node 运行本脚本');
    } else {
      // 用解析出的参数重写整行，保证纯 ASCII
      const lines = raw.split(/\r?\n/);
      const launchIdx = lines.findIndex((l) => /index\.js|openclaw\.mjs/.test(l));
      const port = (launchLine.match(/--port\s+(\d+)/) || [])[1] || '18789';
      const maxOld = (launchLine.match(/--max-old-space-size=(\d+)/) || [])[1];
      const supervisor = /--task-supervisor/.test(launchLine);
      const asciiEntry = linkOk && fs.existsSync(path.join(linkPath, 'dist', 'index.js'))
        ? path.join(linkPath, 'dist', 'index.js')
        : '';
      if (!asciiEntry) {
        issues.push('无法自动修复：ASCII 联接下找不到 dist/index.js');
      } else {
        const newLine = '"' + nodeExe + '"' + (maxOld ? ' --max-old-space-size=' + maxOld : '') +
          ' "' + asciiEntry + '" gateway --port ' + port + (supervisor ? ' --task-supervisor' : '') + ' < NUL';
        lines[launchIdx] = newLine;
        fs.writeFileSync(gatewayCmd, lines.join('\r\n'), 'ascii');
        actions.push('gateway.cmd 启动行已重写为系统 Node + ASCII 入口');
        log('[4/4] 已修复 gateway.cmd 启动行');
      }
    }
  } else if (!usesSandboxNode && !usesNonAsciiPath) {
    log('[4/4] gateway.cmd 启动行正常: ' + launchLine.trim());
  }

  if (!/--port\s+(\d+)/.test(raw)) issues.push('gateway.cmd 未显式指定 --port');
}
if (!fs.existsSync(gatewayVbs)) issues.push('缺少 gateway.vbs（计划任务用它隐藏窗口启动 gateway.cmd）');

const verdict = issues.length === 0 ? 'ok' : 'issues';
const out = { verdict, issues, actions, info };
if (args.json) console.log(JSON.stringify(out, null, 2));
else {
  console.log('');
  console.log('结论: ' + (verdict === 'ok' ? '运行层就绪' : ('发现 ' + issues.length + ' 个问题')));
  for (const i of issues) console.log('  ! ' + i);
  for (const a of actions) console.log('  + ' + a);
  if (issues.length && !args.fix) console.log('提示：加 --fix 可自动修复联接与 gateway.cmd 的 Node 路径');
}
process.exit(issues.length ? 1 : 0);
