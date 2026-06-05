#!/usr/bin/env node
/**
 * Workflow Detector — 跨项目工作流状态检测器
 *
 * 零依赖，纯 Node.js 内置模块。
 * 支持多种项目状态格式的自动检测和标准化输出。
 *
 * 支持格式：
 *   1. pipeline-v1  — docs/pipeline/state-{module}.json (2026award)
 *   2. ccg-task     — .ccg/tasks/{name}/task.json (CCG Workflow)
 *
 * 用法：
 *   const { detectActiveWorkflow } = require('./workflow-detector');
 *   const state = detectActiveWorkflow(process.cwd());
 */

'use strict';

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

// ── 配置 ──────────────────────────────────────────────

const MAX_SEARCH_DEPTH = 20;
const TURN_WINDOW = 10;
const LOOP_THRESHOLD = 3;

const STATE_DIR = (() => {
  const home = process.env.HOME || process.env.USERPROFILE || '';
  return path.join(home, '.claude', 'state', 'workflow');
})();

// ── 工具函数 ──────────────────────────────────────────

function readFileSafe(filePath) {
  try { return fs.readFileSync(filePath, 'utf-8'); } catch { return null; }
}

function readJsonSafe(filePath) {
  try { return JSON.parse(fs.readFileSync(filePath, 'utf-8')); } catch { return null; }
}

function writeJsonSafe(filePath, data) {
  try {
    const dir = path.dirname(filePath);
    if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(filePath, JSON.stringify(data), 'utf-8');
    return true;
  } catch { return false; }
}

function hashPath(absPath) {
  return crypto.createHash('sha256').update(absPath).digest('hex').substring(0, 12);
}

function findProjectRoot(startDir) {
  let dir = startDir || process.cwd();
  for (let i = 0; i < MAX_SEARCH_DEPTH; i++) {
    if (fs.existsSync(path.join(dir, '.git'))) return dir;
    // Also check for common project markers
    if (fs.existsSync(path.join(dir, 'package.json'))) return dir;
    if (fs.existsSync(path.join(dir, 'CLAUDE.md'))) return dir;
    const parent = path.dirname(dir);
    if (parent === dir) break;
    dir = parent;
  }
  return startDir;
}

// ── 格式检测器 ────────────────────────────────────────

/**
 * 检测 2026award pipeline 格式
 * 路径: docs/pipeline/state-{module}.json
 */
function detectPipelineV1(projectRoot) {
  const pipelineDir = path.join(projectRoot, 'docs', 'pipeline');
  if (!fs.existsSync(pipelineDir)) return null;

  try {
    const files = fs.readdirSync(pipelineDir)
      .filter(f => f.startsWith('state-') && f.endsWith('.json') && f !== 'state-template.json');

    // 找活跃的（非 DONE 状态）
    for (const file of files) {
      const state = readJsonSafe(path.join(pipelineDir, file));
      if (!state) continue;
      if (state.pipelineStatus === 'completed' || state.pipelineStatus === 'cancelled' || state.pipelineStatus === 'archived') continue;
      if (!state.pipelineId || !state.module) continue; // 跳过空模板

      const moduleName = file.replace(/^state-/, '').replace(/\.json$/, '');

      // 找到当前阶段
      const stages = state.stages || {};
      let currentStage = state.currentStage || 'IDLE';
      let stageStatus = 'pending';
      let gate = null;
      let nextAction = null;

      if (stages[currentStage]) {
        stageStatus = stages[currentStage].status || 'pending';
        if (stageStatus === 'skipped') continue; // 跳过已完成模块
      }

      // 推断 gate
      if (currentStage === 'STAGE_G1_CONFIRM') gate = 'G1: 需求确认';
      else if (currentStage === 'STAGE_G2_CONFIRM') gate = 'G2: 方案确认';
      else if (currentStage === 'STAGE_5_CR_REVIEW') gate = 'CR: P0/P1确认';
      else if (currentStage === 'STAGE_5_CR_FIX_LOOP') gate = '修复循环中';
      else if (currentStage === 'STAGE_G3_CONFIRM') gate = 'G3: 合入确认';

      // 推断 nextAction
      const stageLabelMap = {
        'IDLE': '等待开始',
        'STAGE_0_RR_GENERATE': '生成需求文档',
        'STAGE_1_ARR_REVIEW': '三模型需求审阅',
        'STAGE_G1_CONFIRM': '等待用户确认需求',
        'STAGE_2_DR_GENERATE': '生成设计方案',
        'STAGE_3_ADR_REVIEW': '三模型设计审阅',
        'STAGE_G2_CONFIRM': '等待用户确认方案',
        'STAGE_4_DEV': 'TDD 开发实现',
        'STAGE_5_CR_REVIEW': '四模型代码审阅',
        'STAGE_5_CR_FIX_LOOP': 'Codex 修复 + 验收',
        'STAGE_6_TR_REVIEW': '测试审阅',
        'STAGE_G3_CONFIRM': '等待用户确认合入',
        'DONE': '已完成'
      };
      nextAction = stageLabelMap[currentStage] || '继续当前阶段';

      // 提取 CR 相关信息
      let crRounds = 0, openP0 = 0, openP1 = 0;
      if (state.artifacts && state.artifacts.crRegistry) {
        crRounds = state.artifacts.crRegistry.roundCount || 0;
        openP0 = state.artifacts.crRegistry.openP0 || 0;
        openP1 = state.artifacts.crRegistry.openP1 || 0;
      }

      return {
        format: 'pipeline-v1',
        projectRoot,
        module: moduleName,
        tier: state.tier || 'Tier2',
        currentStage,
        stageStatus,
        gate,
        nextAction,
        pipelineStatus: state.pipelineStatus || 'active',
        crRounds,
        openP0,
        openP1,
        stateFile: path.join(pipelineDir, file),
        stateDir: pipelineDir
      };
    }
  } catch { /* silent */ }

  return null;
}

/**
 * 检测 CCG task 格式
 * 路径: .ccg/tasks/{name}/task.json
 */
function detectCcgTask(projectRoot) {
  const tasksDir = path.join(projectRoot, '.ccg', 'tasks');
  if (!fs.existsSync(tasksDir)) return null;

  try {
    const dirs = fs.readdirSync(tasksDir)
      .filter(d => {
        if (d === 'archive') return false;
        try {
          const full = path.join(tasksDir, d);
          return fs.statSync(full).isDirectory() && fs.existsSync(path.join(full, 'task.json'));
        } catch { return false; }
      })
      .sort()
      .reverse();

    for (const dir of dirs) {
      const task = readJsonSafe(path.join(tasksDir, dir, 'task.json'));
      if (!task) continue;
      if (task.status === 'completed' || task.status === 'archived') continue;

      return {
        format: 'ccg-task',
        projectRoot,
        module: task.title || task.id || dir,
        tier: 'Tier2',
        currentStage: task.currentPhase || 'unknown',
        stageStatus: task.status || 'in_progress',
        gate: task.gate || null,
        nextAction: task.nextAction || 'Continue current phase',
        pipelineStatus: 'active',
        crRounds: 0,
        openP0: 0,
        openP1: 0,
        stateFile: path.join(tasksDir, dir, 'task.json'),
        stateDir: path.join(tasksDir, dir)
      };
    }
  } catch { /* silent */ }

  return null;
}

// ── 主检测函数 ────────────────────────────────────────

/**
 * 检测当前项目是否有活跃工作流
 * @param {string} cwd - 工作目录
 * @returns {object|null} 标准化工作流状态 或 null
 */
function detectActiveWorkflow(cwd) {
  const projectRoot = findProjectRoot(cwd || process.cwd());
  if (!projectRoot) return null;

  // 按优先级尝试各格式检测器
  const detectors = [detectPipelineV1, detectCcgTask];
  for (const detector of detectors) {
    const state = detector(projectRoot);
    if (state) return state;
  }

  return null;
}

// ── 轮次追踪与死循环检测 ─────────────────────────────

/**
 * 获取本轮次追踪文件路径
 */
function getTurnsPath(state) {
  if (state.format === 'ccg-task') {
    return path.join(state.stateDir, '.turns.json');
  }
  if (state.format === 'pipeline-v1') {
    return path.join(state.stateDir, '.turns.json');
  }
  // 通用回退
  const key = hashPath(state.stateFile);
  return path.join(STATE_DIR, 'turns', `${key}.json`);
}

/**
 * 记录本轮的 phase + action，返回最近 N 轮
 */
function trackTurn(state) {
  const turnsPath = getTurnsPath(state);
  let turns = readJsonSafe(turnsPath) || [];

  turns.push({
    stage: state.currentStage,
    action: state.nextAction || '',
    ts: Date.now()
  });

  // 滚动窗口
  if (turns.length > TURN_WINDOW) turns = turns.slice(-TURN_WINDOW);

  writeJsonSafe(turnsPath, turns);
  return turns;
}

/**
 * 检测死循环：连续 N 轮 stage+action 完全相同
 */
function detectLoop(turns, threshold = LOOP_THRESHOLD) {
  if (!turns || turns.length < threshold) return null;
  const recent = turns.slice(-threshold);
  const key = `${recent[0].stage}|${recent[0].action}`;
  const allSame = recent.every(t => `${t.stage}|${t.action}` === key);
  if (!allSame) return null;
  const elapsed = Math.round((recent[recent.length - 1].ts - recent[0].ts) / 1000);
  return { stage: recent[0].stage, action: recent[0].action, count: threshold, elapsedSec: elapsed };
}

// ── 输出格式化 ────────────────────────────────────────

/**
 * 生成面包屑文本 (UserPromptSubmit hook 注入)
 */
function formatBreadcrumb(state, loop) {
  const lines = ['<workflow-state>'];

  // 项目+模块+阶段
  const stageShort = state.currentStage.replace(/^STAGE_\d+_?/, '').replace(/_/g, ' ');
  lines.push(`📋 ${state.module} | ${state.tier} | ${state.currentStage} (${state.stageStatus})`);

  // Gate + Next
  if (state.gate) {
    lines.push(`⛔ Gate: ${state.gate} | Next: ${state.nextAction}`);
  } else {
    lines.push(`📍 Next: ${state.nextAction}`);
  }

  // CR 信息（如果有）
  if (state.crRounds > 0 || state.openP0 > 0 || state.openP1 > 0) {
    lines.push(`🔍 CR Round ${state.crRounds} | Open: P0×${state.openP0} P1×${state.openP1}`);
  }

  // 死循环警告
  if (loop) {
    lines.push('');
    lines.push(`⚠️ LOOP DETECTED: "${loop.stage}" ×${loop.count} (${loop.elapsedSec}s)`);
    lines.push('🔄 BREAK-LOOP PROTOCOL:');
    lines.push('  1. STOP current approach immediately');
    lines.push('  2. Root-cause analyze: why is this not progressing?');
    lines.push('  3. Options: (a) try alternative approach (b) escalate to user (c) change strategy');
    lines.push('  4. If blocked by external dependency → tell user explicitly');
    lines.push('  5. Do NOT repeat the same action');
  }

  lines.push('</workflow-state>');
  return lines.join('\n');
}

/**
 * 生成会话恢复块 (SessionStart hook 注入)
 */
function formatSessionResume(states) {
  if (!states || states.length === 0) return null;

  const lines = ['<workflow-resume>'];
  lines.push('🔄 检测到活跃工作流：');
  lines.push('');

  for (const state of states) {
    const stageShort = state.currentStage.replace(/^STAGE_\d+_?/, '').replace(/_/g, ' ');
    const projectName = path.basename(state.projectRoot);

    lines.push(`  📁 ${projectName}/${state.module}`);
    lines.push(`     阶段: ${state.currentStage} (${state.stageStatus})`);

    if (state.gate) {
      lines.push(`     ⛔ Gate: ${state.gate}`);
    }

    if (state.crRounds > 0) {
      lines.push(`     🔍 CR Round ${state.crRounds} | P0×${state.openP0} P1×${state.openP1}`);
    }

    lines.push(`     状态文件: ${path.relative(state.projectRoot, state.stateFile)}`);
    lines.push('');
  }

  lines.push('💡 使用 /pipeline:go 继续或查看 workflow-resume 了解详情');
  lines.push('</workflow-resume>');
  return lines.join('\n');
}

/**
 * 输出 Claude Code hook 标准 JSON 格式
 */
function outputHook(eventName, context) {
  process.stdout.write(JSON.stringify({
    hookSpecificOutput: {
      hookEventName: eventName,
      additionalContext: context
    }
  }));
}

// ── 导出 ──────────────────────────────────────────────

module.exports = {
  detectActiveWorkflow,
  detectPipelineV1,
  detectCcgTask,
  findProjectRoot,
  trackTurn,
  detectLoop,
  formatBreadcrumb,
  formatSessionResume,
  outputHook,
  readFileSafe,
  readJsonSafe,
  writeJsonSafe
};
