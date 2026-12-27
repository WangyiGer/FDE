#!/usr/bin/env node
/**
 * build-showcase.cjs — 由真实任务产物、runs.jsonl 账本与 check-artifact.ps1 实跑结果生成根目录《项目架构展示.html》
 * 用法（在项目根目录）：
 *   node .\scripts\build-showcase.cjs
 * 说明：
 *   - 所有输入均相对项目根目录解析，不硬编码个人绝对路径；
 *   - 生成前会剔除正文里可能出现的个人用户目录/项目绝对路径前缀（脱敏）；
 *   - 内嵌 JSON 中的 "<" 统一转义为 \u003c，避免正文中出现 "</script>" 破坏 HTML。
 */
'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..');
const SCRIPTS = path.join(ROOT, 'scripts');
const TEMPLATE = path.join(ROOT, 'dashboard', 'showcase-template.html');
const OUT = path.join(ROOT, '项目架构展示.html');
const GATE_SCRIPT = path.join(SCRIPTS, 'check-artifact.ps1');

function findPwsh() {
  const candidates = [
    process.env.PWSH,
    path.join(process.env.ProgramFiles || 'C:\\Program Files', 'PowerShell', '7', 'pwsh.exe'),
    'pwsh'
  ].filter(Boolean);
  for (const c of candidates) {
    try {
      execFileSync(c, ['-NoProfile', '-Command', '$null'], { stdio: 'ignore', timeout: 15000 });
      return c;
    } catch (_) {}
  }
  throw new Error('找不到 pwsh（PowerShell 7），无法执行 check-artifact.ps1 预检');
}
const PWSH = findPwsh();

function sanitizeText(s) {
  return String(s || '')
    .replace(/[A-Za-z]:\\Users\\[^\\\s"'`]+/gi, '<用户目录>')
    .replace(/[A-Za-z]:\\WangyiGer\\FDE/gi, '<项目目录>')
    .replace(/[A-Za-z]:\\[^\\\s"'`]*FDE\\?/g, '<项目目录>');
}

function readRel(rel) {
  const p = path.join(ROOT, rel);
  if (!fs.existsSync(p)) return '';
  return sanitizeText(fs.readFileSync(p, 'utf8'));
}

// 1. 读取运行账本（精简字段）
const runsPath = path.join(ROOT, 'data', 'runs.jsonl');
const allLines = fs.readFileSync(runsPath, 'utf8').split(/\r?\n/).filter(Boolean);
const runs = allLines.map((l) => {
  const j = JSON.parse(l);
  return {
    id: j.id, ts: j.ts, taskId: j.taskId, stage: j.stage, agent: j.agent, model: j.model,
    seconds: j.seconds, risks: j.risks, gate: j.gate, stars: j.stars || null, note: j.note || ''
  };
});

// 2. 读取真实产物文件
const STAGE_FILE = {
  input: 'input.md', caiji: '01-caiji.md', wenan: '02-wenan.md', cehua: '03-cehua.md',
  jiaoben: '04-jiaoben.md', fengmain: '05-fengmain.md', jianji: '06-jianji.md', fabu: '07-fabu.md'
};
const files = {};
function loadTaskFiles(taskId, keys) {
  files[taskId] = {};
  for (const k of keys) {
    files[taskId][k] = readRel(path.join('tasks', taskId, STAGE_FILE[k]));
  }
}
const CORE_KEYS = ['input', 'wenan', 'cehua', 'jiaoben', 'fengmain', 'jianji', 'fabu'];
loadTaskFiles('FDE-REAL-20261212-002', CORE_KEYS);
loadTaskFiles('DEMO-20261212-005', CORE_KEYS);
loadTaskFiles('FDE-20261212-001', ['caiji', 'input']);

// 3. 与 run-task.ps1 一致的 -Ref / -Ref2 规则
function gateArgsFor(taskDir, stage, agent, isInputWenan) {
  const has = (f) => fs.existsSync(path.join(taskDir, f));
  const args = ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', GATE_SCRIPT, '-Stage', stage, '-Path', path.join(taskDir, STAGE_FILE[stage])];
  if (stage === 'wenan') {
    if (has('01-caiji.md')) args.push('-Ref', path.join(taskDir, '01-caiji.md'));
    else if (has('input.md')) args.push('-Ref', path.join(taskDir, 'input.md'));
  } else if (stage === 'cehua' && has('02-wenan.md')) {
    args.push('-Ref', path.join(taskDir, '02-wenan.md'));
  } else if (stage === 'jiaoben') {
    if (has('03-cehua.md')) args.push('-Ref', path.join(taskDir, '03-cehua.md'));
    if (has('02-wenan.md')) args.push('-Ref2', path.join(taskDir, '02-wenan.md'));
  } else if (stage === 'jianji' && has('04-jiaoben.md')) {
    args.push('-Ref', path.join(taskDir, '04-jiaoben.md'));
  } else if ((stage === 'fengmain' || stage === 'fabu') && agent !== 'script') {
    const prev = stage === 'fengmain' ? (has('04-jiaoben.md') ? '04-jiaoben.md' : '03-cehua.md') : '05-fengmain.md';
    if (has(prev)) args.push('-Ref', path.join(taskDir, prev));
  }
  return args;
}

function runGate(taskId, stage, agent) {
  const taskDir = path.join(ROOT, 'tasks', taskId);
  if (!fs.existsSync(path.join(taskDir, STAGE_FILE[stage]))) return null;
  const args = gateArgsFor(taskDir, stage, agent, false);
  let out = '', code = 0;
  try {
    out = execFileSync(PWSH, args, { cwd: ROOT, encoding: 'utf8', timeout: 30000 });
  } catch (e) {
    code = typeof e.status === 'number' ? e.status : 1;
    out = e.stdout || '';
  }
  const lines = String(out).split(/\r?\n/)
    .map((s) => s.trim())
    .filter((s) => s.includes('[ ok ]') || s.includes('[FAIL]'))
    .map((s) => s.replace(/^.*?(\[ ok \]|\[FAIL\])/, '$1'));
  return { exitCode: code, lines };
}

// 给展示任务挂真实闸门复核结果（挂到对应任务的最终记录上）
function attachGateForFinal(taskId) {
  const rows = runs.filter((r) => r.taskId === taskId);
  const best = {};
  rows.forEach((r) => {
    if (/被 #\d+ 取代/.test(r.note || '')) return;
    if (!(r.stage in best) || r.id > best[r.stage]) best[r.stage] = r.id;
  });
  rows.forEach((r) => {
    if (best[r.stage] === r.id) r.gateResult = runGate(taskId, r.stage, r.agent);
  });
}
attachGateForFinal('FDE-REAL-20261212-002');
attachGateForFinal('DEMO-20261212-005');
attachGateForFinal('FDE-20261212-001');

// 4. 今晚（2026-12-27 23:27–23:35）真实模型预检留档（-NoLedger 运行，临时目录已自动清理）
const precheckRun = {
  id: null,
  ts: '2026-12-27 23:34',
  taskId: 'PRECHECK-232750',
  stage: 'wenan',
  agent: 'ai-wenan',
  model: 'local/qwen3-4b-32k',
  seconds: 424,
  risks: 0,
  gate: 'FAIL',
  stars: null,
  note: '真实模型推理 424s 产出 1407B（合规探针风险 0）；结构闸门 2 项 FAIL（正文偏薄、自然段仅覆盖 4/6），正确拦截。',
  text: [
    '# PRECHECK-232750 · 02 文案拆解（ai-wenan）',
    '',
    '> 模型 local/qwen3-4b-32k · 耗时 424s · 生成于 2026-12-27 23:34',
    '',
    '| 段号 | 原文摘句 | 作用 | 建议时长 | 情绪/风险 |',
    '|-----|----------|------|-----------|-----------|',
    '| 1 | 月薪三万的fde岗位，腾讯竟然免费培训教你入行，到底是图个啥？ | 开场提问 | 2 | 无 |',
    '| 2 | 首先这事是真的，十月二十四号腾讯云正式启动okbafd人才培养计划，首期在北京、深圳、成都三城同步开班。 | 事实陈述 | 3 | 无 |',
    '| 3 | 所以想明白这个事情就有机会知道未来ai在企业市场的红利。 | 价值点 | 2 | 无 |',
    '| 4 | 下面我就来分析一下腾讯到底在图谋什么。 | 过渡句 | 2 | 无 |',
    '| 5 | 第一层是图你在真实场景下的工作流。 | 问题层 | 2 | 无 |',
    '| 6 | 先给他教什么？就三句话解决真问题，产出真方案，沉淀真能力。 | 解决方案 | 2 | 无 |',
    '| 7 | 办成人话，你带着你公司的真实业务来上课，方案在他平台上做，九十天专家给你陪跑。 | 课程设计 | 3 | 无 |',
    '| 8 | 对于打工人来说，这是白捡的技能，也是一个很不错的职业方向。 | 结论 | 2 | 无 |',
    '',
    '钩子判断：前3秒钩子抓得紧：用"月薪3万"的高收益痛点直击观众，引发强烈好奇',
    '结构判断：问题-案例-行动结构（腾讯图谋的三层逻辑）'
  ].join('\n'),
  gateResult: {
    exitCode: 1,
    lines: [
      '[ ok ] 分段表表头正确',
      '[ ok ] 表 8 行',
      '[ ok ] 钩子判断在',
      '[ ok ] 结构判断在',
      '[FAIL] 正文只有 694 字节，拆解太薄',
      '[ ok ] 结尾段已覆盖',
      '[FAIL] 只覆盖 4/6 个自然段（要求 ≥90%），有整段被跳过'
    ]
  }
};

const payload = {
  generatedAt: new Date().toISOString(),
  ledgerCount: runs.length,
  runs,
  files,
  precheckRun
};

const tpl = fs.readFileSync(TEMPLATE, 'utf8');
if (!tpl.includes('__SHOWCASE_DATA__')) throw new Error('模板中缺少 __SHOWCASE_DATA__ 占位符');
const jsonStr = JSON.stringify(payload).replace(/</g, '\\u003c');
const html = tpl.replace('__SHOWCASE_DATA__', jsonStr);
fs.writeFileSync(OUT, html, 'utf8');
console.log(`已生成：${OUT}`);
console.log(`内嵌账本记录 ${runs.length} 条，产物正文 ${Object.values(files).reduce((n, o) => n + Object.keys(o).length, 0)} 份，大小 ${(Buffer.byteLength(html, 'utf8') / 1024).toFixed(1)} KB`);
