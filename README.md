# Claude Workflow State

> **对抗式多模型开发框架** — ARR（需求审阅）→ ADR（设计审阅）→ DEV（TDD 开发）→ CR（代码审阅）→ G3（合入确认）
>
> 全局 Claude Code Hook + 项目级规则与模板。受 [CCG Workflow](https://github.com/fengshao1227/ccg-workflow) v3.0 Hook 引擎启发。

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Node.js](https://img.shields.io/badge/Node.js-18%2B-green)](https://nodejs.org)

---

## 目录

- [快速安装](#快速安装)
- [核心能力](#核心能力)
- [架构概览](#架构概览)
- [对抗式开发流水线](#对抗式开发流水线)
- [全局 Hook 引擎](#全局-hook-引擎)
- [项目规则体系](#项目规则体系)
- [模板与 Schema](#模板与-schema)
- [分层使用模型](#分层使用模型)
- [扩展与定制](#扩展与定制)

---

## 快速安装

```bash
# 一键安装（全局 Hook + 当前项目规则）
curl -fsSL https://raw.githubusercontent.com/T786279007/claude-workflow-state/main/install.sh | bash

# 仅全局 Hook
bash install.sh --hooks-only

# 仅项目规则 + 模板
CLAUDE_PROJECT_DIR=/path/to/project bash install.sh --project-only
```

**前置条件**：Node.js 18+、Claude Code CLI。可选：Codex CLI、Gemini CLI、OpenCode CLI（启用多模型功能）。

安装后**重启 Claude Code** 使 Hook 生效。

---

## 核心能力

```
┌─────────────────────────────────────────────────────────────┐
│                    对抗式开发流水线                           │
│                                                             │
│  需求文档 ──→ ARR (3模型需求审阅) ──→ 🔴修复闭环              │
│      ↓                                                      │
│  设计文档 ──→ ADR (3模型设计审阅) ──→ 🔴修复闭环              │
│      ↓                                                      │
│  TDD 开发 ←── 模型路由 (前端→Gemini, 后端→Codex)             │
│      ↓                                                      │
│  代码变更 ──→ CR (4模型代码审阅) ──→ 🔄 自动修复循环          │
│      ↓                                                      │
│  G3 合入确认 ──→ main                                        │
│                                                             │
│  全流程由 Pipeline 编排层 + Hook 引擎驱动                      │
└─────────────────────────────────────────────────────────────┘
```

### ARR（对抗式需求审阅）
- **模型**：Claude + Gemini + OpenCode（三模型强制）
- **维度**：需求清晰度、完整性、业务合理性、技术可行性、范围与依赖
- **严重级**：🔴需求缺陷 / 🟡需求风险 / 🔵需求建议 / ⚪遗漏项
- **闭环**：仅🔴进入修复+验收；🟡🟡🔵⚪ 仅记录

### ADR（对抗式设计审阅）
- **模型**：Claude + Gemini + OpenCode（三模型强制）
- **维度**：架构合理性、技术选型、风险评估、可行性、需求对齐、系统兼容
- **严重级**：🔴设计缺陷 / 🟡设计风险 / 🔵设计建议 / ⚪遗漏项
- **闭环**：仅🔴进入修复+验收

### CR（对抗式代码审阅）
- **模型**：Claude + Codex + Gemini + OpenCode（四模型强制）
- **维度**：逻辑正确性、边界条件、数据一致性、权限安全、测试质量、生产风险、可维护性
- **严重级**：P0 阻断 / P1 高优先 / P2 一般
- **闭环**：P0/P1 确认 → FixPackage → Codex TDD 修复 → 原模型验收 → 新鲜模型复核 → 循环至收敛

### Hook 引擎
- **状态面包屑**：每轮用户消息自动注入当前流水线阶段
- **死循环检测**：连续 3 轮同一 stage+action → Break-Loop Protocol
- **会话恢复**：上下文压缩后自动恢复工作流状态

---

## 架构概览

```
claude-workflow-state/
├── install.sh                        # 一键安装器
├── hooks/                            # 全局 Hook (安装到 ~/.claude/)
│   ├── workflow-state.js             #   UserPromptSubmit: 状态面包屑 + 死循环检测
│   └── workflow-resume.js            #   SessionStart: 工作流恢复
├── lib/
│   └── workflow-detector.js          #   共享检测器 (pipeline-v1 + ccg-task)
├── rules/                            # 项目规则 (安装到 .claude/rules/)
│   ├── adversarial-rr.md             #   对抗式需求审阅 (ARR)
│   ├── adversarial-dr.md             #   对抗式设计审阅 (ADR)
│   ├── adversarial-cr.md             #   对抗式代码审阅 (CR)
│   ├── pipeline.md                   #   流水线编排规则
│   ├── pipeline-go.md                #   智能入口 /pipeline:go
│   ├── pipeline-state-machine.md     #   状态机 (back/cancel/jump-to)
│   ├── model-routing.md              #   模型路由 (前端→Gemini, 后端→Codex)
│   ├── spec-evolution.md             #   Spec 进化 (CR→PRD/Design 反馈)
│   └── skill-layered-usage.md        #   分层使用模型 (Tier 1/2/3)
└── templates/                        # 项目模板 (安装到 docs/)
    ├── CLAUDE.md                     #   项目 CLAUDE.md 模板
    └── docs/
        ├── cr/                       #   CR: schemas, prompts, output guides
        ├── adr/                      #   ADR: schemas, prompts, output guides
        ├── arr/                      #   ARR: schemas, prompts, output guides
        └── pipeline/                 #   Pipeline: state template, schemas, protocols
```

---

## 对抗式开发流水线

### 完整流程

```
IDLE
 → STAGE_0_RR_GENERATE  需求自动生成（多模型对抗式）
 → STAGE_1_ARR_REVIEW   需求审阅（3模型）
 → STAGE_G1_CONFIRM     👤 用户确认需求
 → STAGE_2_DR_GENERATE  方案自动生成（多模型对抗式）
 → STAGE_3_ADR_REVIEW   方案审阅（3模型）
 → STAGE_G2_CONFIRM     👤 用户确认方案
 → STAGE_4_DEV          TDD 开发（模型路由）
 → STAGE_5_CR_REVIEW    代码审阅（4模型）
 → STAGE_5_CR_FIX_LOOP  自动修复循环（🔄）
 → STAGE_G3_CONFIRM     👤 用户确认合入
 → DONE
```

### 智能入口 `/pipeline:go`

一个命令自动分析任务意图、检测已有产物、匹配 Tier 分层、规划需跳过的阶段：

```
/pipeline:go "给系数分配加个 Excel 导出功能"

→ Phase 1: 意图分析（taskType/complexity/domain/riskLevel）
→ Phase 2: 产物检测（扫描已有 PRD/Design/Registry/State）
→ Phase 3: 分层映射（Tier 1/2/3）
→ Phase 4: 阶段规划（决定跳/跑哪些阶段 + 起始点）
→ Phase 5: 计划展示 → 👤 确认 → 执行
```

### 用户门禁

| 门禁 | 触发条件 | 操作 |
|------|---------|------|
| **G1** | ARR 完毕 + 无 open 🔴 | 确认需求 → 进入方案生成 |
| **G2** | ADR 完毕 + 无 open 🔴 | 确认方案 → 进入开发 |
| **G3** | CR 收敛 | 确认合入 → main |

### CR 自动修复循环

```
CR 发现 P0/P1
  → FixPackage 生成
  → Codex TDD 修复
  → 原发现模型验收
  → 新鲜模型复核
  → 仍有 P0/P1 → 重跑 CR → ...
  → 本轮无新 P0/P1 → 收敛
```

**收敛条件**：①无新 P0/P1 ②P0 修复失败 2 次 → 人工 ③P1 修复失败 1 次 → 人工或降级

### 模型路由（DEV 阶段）

| 变更类型 | 主模型 | 监督 |
|---------|--------|------|
| 前端 (`.tsx`, `components/`) | Gemini | Claude |
| 后端 (`.ts`, `services/`) | Codex | Claude |
| 全栈 (前后端同时变更) | Gemini + Codex 并行 | Claude |
| 配置 / 安全敏感 | Claude | — |

### Spec 进化

CR 发现可反馈到上游文档：
- **prd_gap** → 重开 ARR（精简模式）
- **design_gap** → 重开 ADR（精简模式）
- **historical_debt** → 跨 3 轮 CR → 自动提升为正式上游 Finding

---

## 全局 Hook 引擎

### 状态面包屑（UserPromptSubmit）

每轮用户消息后自动注入：

```
<workflow-state>
📋 coefficient-allocation | Tier2 | STAGE_5_CR_REVIEW (in_progress)
⛔ Gate: CR: P0/P1确认 | Next: 四模型代码审阅
🔍 CR Round 2 | Open: P0×1 P1×3
</workflow-state>
```

### 死循环检测

连续 3 轮同一 stage+action → Break-Loop Protocol：

```
⚠️ LOOP DETECTED: "STAGE_5_CR_REVIEW" ×3 (180s)
🔄 BREAK-LOOP PROTOCOL:
  1. STOP current approach immediately
  2. Root-cause analyze: why is this not progressing?
  3. Options: (a) try alternative approach (b) escalate to user
  4. If blocked by external dependency → tell user explicitly
  5. Do NOT repeat the same action
```

### 会话恢复（SessionStart）

上下文压缩/清空后自动恢复：

```
<workflow-resume>
🔄 检测到活跃工作流：
  📁 2026award/coefficient-allocation
     阶段: STAGE_5_CR_REVIEW (in_progress)
     ⛔ Gate: CR: P0/P1确认
     🔍 CR Round 2 | P0×1 P1×3
</workflow-resume>
```

### 支持的状态格式

| 格式 | 路径 | 来源 |
|------|------|------|
| `pipeline-v1` | `docs/pipeline/state-{module}.json` | 本框架 |
| `ccg-task` | `.ccg/tasks/{name}/task.json` | CCG Workflow |

---

## 项目规则体系

安装后项目 `.claude/rules/` 包含 9 个规则文件：

| 规则 | 内容 | 行数 |
|------|------|:--:|
| `adversarial-rr.md` | ARR：三模型需求审阅、Requirements Finding Registry、轻量闭环 | ~600 |
| `adversarial-dr.md` | ADR：三模型设计审阅、Design Finding Registry、轻量闭环 | ~580 |
| `adversarial-cr.md` | CR：四模型代码审阅、Finding Registry、FixPackage、Verdict、自动修复循环 | ~1050 |
| `pipeline.md` | 流水线编排：10 阶段流程、自动触发规则、状态持久化、降级 | ~250 |
| `pipeline-go.md` | 智能入口：5 阶段分析、产物检测、分层映射、阶段跳过规则 | ~300 |
| `pipeline-state-machine.md` | 状态机：back/cancel/jump-to 操作、归档、门禁交互 | ~260 |
| `model-routing.md` | 模型路由：文件分类算法、路由决策、安全覆盖、并行编排 | ~220 |
| `spec-evolution.md` | Spec 进化：上溯影响分析、漂移检测、历史债务提升 | ~280 |
| `skill-layered-usage.md` | 分层模型：Tier 1/2/3 定义、技能可用性、决策树 | ~230 |

### Tier 分层

| Tier | 场景 | ARR | ADR | CR | 合入 main |
|------|------|:--:|:--:|:--:|:--:|
| **Tier 1** | 原型/探索 | 跳过⚠️ | 跳过⚠️ | 跳过⚠️ | ❌ |
| **Tier 2** | 日常开发 | ✅ | ✅ | ✅ | 需升级 |
| **Tier 3** | 正式交付 | ✅ | ✅ | ✅ | ✅ |

---

## 模板与 Schema

安装后项目 `docs/` 包含完整模板体系：

```
docs/
├── pipeline/
│   ├── state-template.json          # Pipeline 状态模板
│   ├── schemas.md                   # PipelineState / PipelinePlan Schema
│   ├── archive-schema.md            # 归档清单 Schema
│   ├── pipeline-go-protocol.md      # 智能入口协议
│   ├── model-routing-protocol.md    # 模型路由协议
│   ├── spec-evolution-protocol.md   # Spec 进化协议
│   ├── dr-generate-protocol.md      # 设计生成协议
│   ├── rr-generate-protocol.md      # 需求生成协议
│   └── prompts/                     # 生成 Prompt 模板
├── cr/
│   ├── schemas.md                   # Finding / FixTask / Verdict Schema
│   ├── output-format-guide.md       # 输出格式模板
│   ├── prompt-templates.md          # Reviewer / Aggregator / Fixer Prompts
│   ├── metrics-spec.md              # 七组指标定义
│   ├── report-template.md           # 最终报告模板
│   └── findings/index.json          # Registry 索引
├── adr/
│   ├── schemas.md                   # Design Finding / Verdict Schema
│   ├── output-format-guide.md       # 输出格式模板
│   ├── prompt-templates.md          # Reviewer / Aggregator / Verdict Prompts
│   ├── metrics-spec.md              # 指标定义
│   ├── report-template.md           # 报告模板
│   └── findings/index.json          # Registry 索引
└── arr/
    ├── schemas.md                   # Requirements Finding / Verdict Schema
    ├── output-format-guide.md       # 输出格式模板
    ├── prompt-templates.md          # Reviewer / Aggregator / Verdict Prompts
    ├── metrics-spec.md              # 指标定义
    ├── report-template.md           # 报告模板
    └── findings/index.json          # Registry 索引
```

---

## 分层使用模型

```
收到开发任务
  ├─ 是探索/原型/学习？
  │   └─ Tier 1 → 标记 ⚠️ 未经过对抗式审阅，禁止合入 main
  ├─ 是正式功能/Bug/重构？
  │   └─ Tier 2 → ARR + ADR + TDD + CR + workflow 记录
  └─ 要合入 main / 发布？
      └─ Tier 3 → 完整 CR + P0 闭环 + 审阅报告
```

---

## 扩展与定制

### 添加新状态格式

在 `lib/workflow-detector.js` 的 detectors 数组中注册：

```javascript
function detectMyFormat(projectRoot) {
  // 返回标准化结构 或 null
}

// 注册（越前优先级越高）
const detectors = [detectPipelineV1, detectCcgTask, detectMyFormat];
```

### 自定义规则强度

在 `.claude/rules/` 中修改对应规则文件的豁免条件、严重级定义、模型要求。

### 降级策略

所有审阅阶段（ARR/ADR/CR）内置模型不可用自动降级：
- ≥2 模型完成 → 直接汇总，不等慢模型
- 全 failed → Claude 独立审阅，标记"全降级"

---

## 卸载

```bash
# Hook 脚本
rm ~/.claude/scripts/hooks/workflow-state.js
rm ~/.claude/scripts/hooks/workflow-resume.js
rm ~/.claude/scripts/lib/workflow-detector.js

# 恢复 hooks.json 备份
cp ~/.claude/hooks/hooks.json.backup-* ~/.claude/hooks/hooks.json

# 项目规则（手动删除不需要的）
rm .claude/rules/adversarial-*.md
```

---

## 灵感来源

- [CCG Workflow](https://github.com/fengshao1227/ccg-workflow) v3.0 — Hook 引擎、任务持久化、死循环检测、策略引擎
- [2026award](https://github.com/T786279007/2026award) — ARR/ADR/CR 对抗式审阅体系、流水线编排、Spec 进化

## License

MIT
