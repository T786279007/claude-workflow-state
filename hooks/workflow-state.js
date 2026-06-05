#!/usr/bin/env node
/**
 * Workflow State Hook — UserPromptSubmit
 *
 * 每轮用户消息时注入当前工作流状态面包屑。
 * 包含死循环检测：连续 3 轮同一 stage+action 触发 Break-Loop Protocol。
 *
 * 零依赖，纯 Node.js 内置模块。
 * 运行时间 < 0.1s，静默失败。
 */

'use strict';

const {
  detectActiveWorkflow,
  trackTurn,
  detectLoop,
  formatBreadcrumb,
  outputHook
} = require('../lib/workflow-detector');

const MAX_STDIN = 256 * 1024; // 256KB max input

try {
  // 读取 hook 输入
  let raw = '';
  if (!process.stdin.isTTY) {
    const chunks = [];
    let total = 0;
    // 同步读取（hook 输入通常很小）
    const { readFileSync } = require('fs');
    try {
      raw = readFileSync(0, 'utf-8');
      if (raw.length > MAX_STDIN) raw = raw.substring(0, MAX_STDIN);
    } catch {
      // stdin 不可读，静默退出
      process.exit(0);
    }
  }

  if (!raw) process.exit(0);

  // 获取工作目录
  const cwd = process.env.CLAUDE_PROJECT_DIR || process.cwd();

  // 检测活跃工作流
  const state = detectActiveWorkflow(cwd);
  if (!state) process.exit(0);

  // 记录本轮 + 检测死循环
  const turns = trackTurn(state);
  const loop = detectLoop(turns);

  // 生成面包屑
  const breadcrumb = formatBreadcrumb(state, loop);

  // 输出
  outputHook('UserPromptSubmit', breadcrumb);
} catch {
  // 静默失败 — 不阻塞 Claude
  process.exit(0);
}
