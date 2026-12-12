/**
 * verify-state.cjs — Gateway 启动前的数据/配置验收
 *
 * 检查项：
 *   1) openclaw.json 可解析，agents.entries 里的 workspace / agentDir 是否存在、AGENTS.md 是否有内容；
 *   2) 状态库是否可写盘且非空（避免重演"状态库在坏盘上，SQLite 锁等待超时"）；
 *   3) 每个 Agent 的 model 是否在 providers 里注册（或留给默认）；
 *   4) Gateway health 是否 live（可选，--gateway）；
 *   5) Ollama 是否可达、Agent 引用的本地模型是否存在（可选，--ollama）。
 *
 * 用法：
 *   node verify-state.cjs [--config <path>] [--gateway] [--ollama] [--json] [--report <file>]
 *
 * 退出码：0 全部通过；1 有失败项
 */
'use strict';

const fs = require('fs');
const path = require('path');
const os = require('os');

const args = { config: '', gateway: false, ollama: false, json: false, report: '' };
for (let i = 2; i < process.argv.length; i++) {
  const a = process.argv[i];
  if (a === '--config') args.config = process.argv[++i] || '';
  else if (a === '--gateway') args.gateway = true;
  else if (a === '--ollama') args.ollama = true;
  else if (a === '--json') args.json = true;
  else if (a === '--report') args.report = process.argv[++i] || '';
  else if (a === '-h' || a === '--help') {
    console.log('用法: node verify-state.cjs [--config <path>] [--gateway] [--ollama] [--json] [--report <file>]');
    process.exit(0);
  }
}

const checks = [];
function add(level, name, detail) {
  checks.push({ level, name, detail });
  if (!args.json) {
    const mark = level === 'ok' ? '✓' : level === 'warn' ? '!' : '✗';
    console.log(mark + ' ' + name + (detail ? ' — ' + detail : ''));
  }
}

const configPath = args.config || path.join(os.homedir(), '.openclaw', 'openclaw.json');

// ---------- 1. 配置 ----------
let cfg = null;
if (!fs.existsSync(configPath)) {
  add('fail', '配置文件存在', configPath + ' 不存在');
} else {
  try {
    cfg = JSON.parse(fs.readFileSync(configPath, 'utf8'));
    add('ok', '配置可解析', configPath);
  } catch (e) {
    add('fail', '配置可解析', e.message);
  }
}

// ---------- 2. Agent 与 workspace ----------
const entries = cfg && cfg.agents && cfg.agents.entries ? cfg.agents.entries : {};
const agentIds = Object.keys(entries);
if (agentIds.length === 0) add('fail', 'Agent 清单', 'agents.entries 为空');
else add('ok', 'Agent 数量', agentIds.length + ' 个：' + agentIds.join(', '));

const providers = cfg && cfg.models && cfg.models.providers ? cfg.models.providers : {};
const registeredModels = new Set();
for (const [pid, p] of Object.entries(providers)) {
  const models = Array.isArray(p && p.models) ? p.models : [];
  for (const m of models) {
    if (m && m.id) registeredModels.add(pid + '/' + m.id);
  }
}
const defaults = (cfg && cfg.agents && cfg.agents.defaults) || {};

for (const id of agentIds) {
  const a = entries[id] || {};
  const ws = a.workspace;
  const dir = a.agentDir;

  if (!ws) add('fail', id + ' · workspace 已配置', '缺 workspace');
  else if (!fs.existsSync(ws)) add('fail', id + ' · workspace 存在', ws + ' 不存在');
  else {
    const agentsMd = path.join(ws, 'AGENTS.md');
    if (!fs.existsSync(agentsMd)) add('warn', id + ' · AGENTS.md', '未找到（角色规则可能只剩 config 身份）');
    else {
      const size = fs.statSync(agentsMd).size;
      if (size < 200) add('warn', id + ' · AGENTS.md', '只有 ' + size + ' 字节，内容过少');
      else add('ok', id + ' · AGENTS.md', size + ' 字节');
    }
    // 工作目录可写性（只探测一次层级）
    try {
      const probe = path.join(ws, '.verify-write.tmp');
      fs.writeFileSync(probe, 'ok', 'utf8');
      fs.unlinkSync(probe);
      add('ok', id + ' · workspace 可写', ws);
    } catch (e) {
      add('fail', id + ' · workspace 可写', e.message + '（坏盘或只读？）');
    }
  }

  if (!dir) add('warn', id + ' · agentDir', '未配置，将使用默认目录');
  else if (!fs.existsSync(dir)) add('warn', id + ' · agentDir', dir + ' 不存在（首次运行会创建）');
  else {
    const db = path.join(dir, 'openclaw-agent.sqlite');
    if (!fs.existsSync(db)) add('warn', id + ' · 状态库', '尚无 openclaw-agent.sqlite（首次运行会创建）');
    else {
      const size = fs.statSync(db).size;
      if (size <= 0) add('fail', id + ' · 状态库非空', db + ' 是空文件');
      else add('ok', id + ' · 状态库', (size / 1024).toFixed(0) + ' KB');
    }
    // 目录可写
    try {
      const probe = path.join(dir, '.verify-write.tmp');
      fs.writeFileSync(probe, 'ok', 'utf8');
      fs.unlinkSync(probe);
      add('ok', id + ' · 状态库可写', dir);
    } catch (e) {
      add('fail', id + ' · 状态库可写', e.message + '（这就是 SQLite 锁等待超时的根因）');
    }
  }

  const model = a.model || defaults.model;
  if (!model) add('warn', id + ' · 模型', '未指定，也没有默认模型');
  else if (registeredModels.has(model)) add('ok', id + ' · 模型已注册', model);
  else add('warn', id + ' · 模型已注册', model + ' 不在 providers 列表里');

  // 运行期实际状态库：OpenClaw 默认把会话写在 ~/.openclaw/agents/<id>/agent
  const runtimeDir = path.join(os.homedir(), '.openclaw', 'agents', id, 'agent');
  const runtimeDb = path.join(runtimeDir, 'openclaw-agent.sqlite');
  if (fs.existsSync(runtimeDb)) {
    const st = fs.statSync(runtimeDb);
    const configuredDb = dir ? path.join(dir, 'openclaw-agent.sqlite') : '';
    const configuredMtime = configuredDb && fs.existsSync(configuredDb) ? fs.statSync(configuredDb).mtimeMs : 0;
    if (configuredMtime > st.mtimeMs + 5000) {
      add('warn', id + ' · 状态库位置', '配置的 agentDir 比默认目录更新，需确认到底在用哪个');
    } else {
      add('ok', id + ' · 运行期状态库', (st.size / 1024).toFixed(0) + ' KB @ ' + runtimeDir);
    }
    try {
      const probe = path.join(runtimeDir, '.verify-write.tmp');
      fs.writeFileSync(probe, 'ok', 'utf8');
      fs.unlinkSync(probe);
      add('ok', id + ' · 运行期状态库可写', runtimeDir);
    } catch (e) {
      add('fail', id + ' · 运行期状态库可写', e.message);
    }
  } else if (dir && fs.existsSync(path.join(dir, 'openclaw-agent.sqlite'))) {
    add('warn', id + ' · 运行期状态库', '默认目录没有库，活动库在配置的 agentDir 里（首次运行前）');
  }
}

// ---------- 3. 全局状态库 ----------
const stateDir = path.join(os.homedir(), '.openclaw', 'state');
const stateDb = path.join(stateDir, 'openclaw.sqlite');
if (!fs.existsSync(stateDb)) add('warn', '全局状态库', '未找到 ' + stateDb + '（Gateway 首次启动会创建）');
else {
  add('ok', '全局状态库', (fs.statSync(stateDb).size / 1024 / 1024).toFixed(1) + ' MB');
  try {
    const probe = path.join(stateDir, '.verify-write.tmp');
    fs.writeFileSync(probe, 'ok', 'utf8');
    fs.unlinkSync(probe);
    add('ok', '全局状态库可写', stateDir);
  } catch (e) {
    add('fail', '全局状态库可写', e.message);
  }
}

// ---------- 4. Gateway health ----------
function httpGetJson(url, timeoutMs) {
  return new Promise((resolve, reject) => {
    const http = require('http');
    const req = http.get(url, { agent: false, timeout: timeoutMs }, (res) => {
      let data = '';
      res.setEncoding('utf8');
      res.on('data', (c) => (data += c));
      res.on('end', () => resolve({ status: res.statusCode, body: data }));
    });
    req.on('timeout', () => req.destroy(new Error('timeout ' + timeoutMs + 'ms')));
    req.on('error', reject);
  });
}

async function checkGateway() {
  if (!args.gateway) return;
  const url = 'http://127.0.0.1:18789/health';
  try {
    const r = await httpGetJson(url, 5000);
    if (r.status === 200 && /live/.test(r.body)) add('ok', 'Gateway health', r.body.trim());
    else add('fail', 'Gateway health', 'HTTP ' + r.status + ' ' + r.body.slice(0, 120));
  } catch (e) {
    add('fail', 'Gateway health', '连不上 ' + url + ' :: ' + e.message);
  }
}

async function checkOllama() {
  if (!args.ollama) return;
  const modelsWanted = new Set();
  for (const id of agentIds) {
    const model = (entries[id] && entries[id].model) || defaults.model || '';
    if (/^local\//.test(model)) modelsWanted.add(model.slice('local/'.length));
  }
  try {
    const r = await httpGetJson('http://127.0.0.1:11434/api/tags', 5000);
    const body = JSON.parse(r.body || '{}');
    const names = (body.models || []).map((m) => m.name);
    const base = new Set(names.concat(names.map((n) => String(n).split(':')[0])));
    add('ok', 'Ollama 可达', names.length + ' 个本地模型');
    for (const m of modelsWanted) {
      if (base.has(m) || base.has(m + ':latest')) add('ok', 'Ollama 模型存在', m);
      else add('fail', 'Ollama 模型存在', m + ' 未导入');
    }
  } catch (e) {
    add('fail', 'Ollama 可达', '127.0.0.1:11434 连不上 :: ' + e.message);
  }
}

(async () => {
  await checkGateway();
  await checkOllama();

  const fails = checks.filter((c) => c.level === 'fail');
  const warns = checks.filter((c) => c.level === 'warn');
  const summary = { verdict: fails.length ? 'fail' : 'pass', ok: checks.length - fails.length - warns.length, warn: warns.length, fail: fails.length };
  const payload = { generatedAt: new Date().toISOString(), configPath, summary, checks };

  if (args.json) console.log(JSON.stringify(payload, null, 2));
  else {
    console.log('');
    console.log('结论: ' + (fails.length ? ('未通过（' + fails.length + ' 项失败）') : '通过') + ' · ok=' + summary.ok + ' warn=' + summary.warn + ' fail=' + summary.fail);
  }
  if (args.report) {
    fs.mkdirSync(path.dirname(args.report), { recursive: true });
    fs.writeFileSync(args.report, JSON.stringify(payload, null, 2), 'utf8');
    if (!args.json) console.log('报告: ' + args.report);
  }
  process.exitCode = fails.length ? 1 : 0;
})();
