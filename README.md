# Claude Workflow State

> 全局 Claude Code Hook — 跨项目工作流状态追踪、死循环检测、会话自动恢复。

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Node.js](https://img.shields.io/badge/Node.js-18%2B-green)](https://nodejs.org)

**Claude Workflow State** 是一组全局 Claude Code Hook，受到 [CCG Workflow](https://github.com/fengshao1227/ccg-workflow) v3.0 Hook 引擎的启发，为 Claude Code 提供运行时工作流状态感知能力。

---

## 核心能力

| 能力 | Hook 事件 | 说明 |
|------|-----------|------|
| **状态面包屑** | `UserPromptSubmit` | 每轮用户消息自动注入当前流水线/任务状态 |
| **死循环检测** | `UserPromptSubmit` | 连续 3 轮同一 stage+action 触发 Break-Loop Protocol |
| **会话恢复** | `SessionStart` | 上下文压缩/清空后自动恢复工作流状态 |

## 效果演示

**每轮消息后自动注入：**
```
<workflow-state>
📋 coefficient-allocation | Tier2 | STAGE_5_CR_REVIEW (in_progress)
⛔ Gate: CR: P0/P1确认 | Next: 四模型代码审阅
🔍 CR Round 2 | Open: P0×1 P1×3
</workflow-state>
```

**连续 3 轮无进展时触发死循环警告：**
```
⚠️ LOOP DETECTED: "STAGE_5_CR_REVIEW" ×3 (180s)
🔄 BREAK-LOOP PROTOCOL:
  1. STOP current approach immediately
  2. Root-cause analyze: why is this not progressing?
  3. Options: (a) try alternative approach (b) escalate to user
  4. If blocked by external dependency → tell user explicitly
  5. Do NOT repeat the same action
```

**上下文压缩后自动恢复：**
```
<workflow-resume>
🔄 检测到活跃工作流：
  📁 2026award/coefficient-allocation
     阶段: STAGE_5_CR_REVIEW (in_progress)
     ⛔ Gate: CR: P0/P1确认
     🔍 CR Round 2 | P0×1 P1×3
</workflow-resume>
```

## 快速安装

```bash
curl -fsSL https://raw.githubusercontent.com/T786279007/claude-workflow-state/main/install.sh | bash
```

或本地安装：
```bash
git clone https://github.com/T786279007/claude-workflow-state.git
cd claude-workflow-state
bash install.sh
```

**前置条件**：Node.js 18+、Claude Code CLI。

## 支持的状态格式

自动检测，无需配置：

| 格式 | 路径 | 来源 |
|------|------|------|
| `pipeline-v1` | `docs/pipeline/state-{module}.json` | 2026award 多模型对抗式流水线 |
| `ccg-task` | `.ccg/tasks/{name}/task.json` | CCG Workflow 任务系统 |

检测器按优先级尝试各格式，首个匹配即返回。无活跃工作流时静默退出（零开销）。

## 架构

```
~/.claude/
├── scripts/
│   ├── lib/
│   │   └── workflow-detector.js    ← 共享检测器（格式无关）
│   └── hooks/
│       ├── workflow-state.js       ← UserPromptSubmit hook
│       └── workflow-resume.js      ← SessionStart hook
└── hooks/
    └── hooks.json                  ← 新增 2 条 hook 注册
```

### 执行流程

```
用户输入消息
  → UserPromptSubmit 事件触发
  → workflow-state.js:
      1. 读取 CLAUDE_PROJECT_DIR 环境变量
      2. 调用 workflow-detector.js:
         a. 扫描 docs/pipeline/state-*.json → pipeline-v1 格式
         b. 扫描 .ccg/tasks/*/task.json → ccg-task 格式
         c. 返回标准化状态 或 null
      3. 若有活跃状态 → trackTurn（写入 .turns.json）
      4. detectLoop（检查最近 3 轮是否重复）
      5. formatBreadcrumb（生成面包屑文本）
      6. 输出 {"hookSpecificOutput": {"additionalContext": "..."}}
  → Claude 上下文获得状态面包屑

会话启动/压缩/清空
  → SessionStart 事件触发
  → workflow-resume.js:
      1. 检测当前项目 + 已知项目的活跃工作流
      2. formatSessionResume（生成恢复摘要）
      3. 注入 Claude 上下文
```

### 核心设计原则

- **零依赖** — 纯 Node.js 内置模块，无需 `npm install`
- **静默失败** — 所有异常 catch 后 exit 0，永不阻塞 Claude
- **高性能** — UserPromptSubmit hook 执行时间 < 50ms（限制 3s）
- **格式无关** — 检测器注册模式，新格式只需实现一个 detector 函数

## 扩展：添加新格式

在 `workflow-detector.js` 中添加检测函数：

```javascript
function detectMyFormat(projectRoot) {
  // 1. 检查标识文件是否存在
  // 2. 读取状态数据
  // 3. 返回标准化结构 或 null
  return {
    format: 'my-format',
    projectRoot,
    module: '...',
    currentStage: '...',
    stageStatus: '...',
    gate: null,
    nextAction: '...',
    pipelineStatus: 'active',
    crRounds: 0,
    openP0: 0,
    openP1: 0,
    stateFile: '...',
    stateDir: '...'
  };
}

// 注册到 detectors 数组
const detectors = [detectPipelineV1, detectCcgTask, detectMyFormat];
```

## 卸载

```bash
# 移除 hook 脚本
rm ~/.claude/scripts/hooks/workflow-state.js
rm ~/.claude/scripts/hooks/workflow-resume.js
rm ~/.claude/scripts/lib/workflow-detector.js

# 从 hooks.json 中移除注册项（手动编辑，删除含 workflow-state/workflow-resume 的条目）
# 或恢复安装时自动创建的备份：
cp ~/.claude/hooks/hooks.json.backup-* ~/.claude/hooks/hooks.json
```

## 灵感来源

- [CCG Workflow](https://github.com/fengshao1227/ccg-workflow) v3.0 — Hook 引擎、Task Persistence、死循环检测
- [2026award 多模型对抗式流水线](https://github.com/txs/2026award) — Pipeline State 格式、ARR/ADR/CR 体系

## License

MIT
