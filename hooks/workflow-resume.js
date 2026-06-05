#!/usr/bin/env node
/**
 * Workflow Resume Hook — SessionStart
 *
 * 会话启动/清空/压缩后自动恢复工作流状态。
 * 扫描当前项目及已知项目目录，检测活跃流水线/任务。
 *
 * 零依赖，纯 Node.js 内置模块。
 * 运行时间 < 0.5s，静默失败。
 */

'use strict';

const path = require('path');
const fs = require('fs');
const {
  detectActiveWorkflow,
  findProjectRoot,
  formatSessionResume,
  outputHook,
  readJsonSafe
} = require('../lib/workflow-detector');

try {
  const cwd = process.env.CLAUDE_PROJECT_DIR || process.cwd();

  // 收集所有检测到的活跃工作流
  const allStates = [];

  // 1. 当前项目
  const currentState = detectActiveWorkflow(cwd);
  if (currentState) {
    allStates.push(currentState);
  }

  // 2. 扫描已知项目目录（从 memory 中获取项目列表）
  const projectsBase = path.join(
    process.env.HOME || process.env.USERPROFILE || '',
    '.claude', 'projects'
  );

  if (fs.existsSync(projectsBase)) {
    try {
      const entries = fs.readdirSync(projectsBase, { withFileTypes: true });

      // 从目录名推断项目路径
      const seenRoots = new Set([cwd]);
      for (const entry of entries) {
        if (!entry.isDirectory()) continue;

        // 尝试从项目目录名重建路径
        // 格式: -Users-txs-Desktop-2026award → /Users/txs/Desktop/2026award
        const raw = entry.name;
        // 跳过当前项目（已检测）
        if (raw === '-') continue;

        // 尝试多种路径解析方式
        const possiblePaths = [];

        // 方式1: 标准 '-' → '/' 替换
        if (raw.startsWith('-')) {
          const reconstructed = raw.replace(/^-/, '').replace(/-/g, '/');
          possiblePaths.push('/' + reconstructed);
        }

        // 方式2: 从 memory/MEMORY.md 读取项目信息
        const memoryFile = path.join(projectsBase, raw, 'memory', 'MEMORY.md');
        // (memory 文件只记录 memory 内容，不含路径，跳过)

        for (const projectPath of possiblePaths) {
          if (!fs.existsSync(projectPath)) continue;
          if (seenRoots.has(projectPath)) continue;
          seenRoots.add(projectPath);

          const state = detectActiveWorkflow(projectPath);
          if (state) {
            allStates.push(state);
          }
        }
      }
    } catch { /* silent */ }
  }

  if (allStates.length === 0) process.exit(0);

  const resumeBlock = formatSessionResume(allStates);
  if (!resumeBlock) process.exit(0);

  outputHook('SessionStart', resumeBlock);
} catch {
  process.exit(0);
}
