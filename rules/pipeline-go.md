---
description: 流水线智能入口 — 一个命令自动分析意图、检测产物、匹配分层、规划阶段，替代手动触发各阶段
globs: *
alwaysApply: true
inclusion: always
---

# 流水线智能入口 `/pipeline:go`

> 关联：`pipeline.md` `pipeline-go-protocol.md` `skill-layered-usage.md`
> 协议：`docs/pipeline/pipeline-go-protocol.md`
> Schema：`docs/pipeline/schemas.md`（PipelinePlan）

---

## TL;DR

`/pipeline:go "自然语言任务描述"` → 五阶段分析 → 展示 Pipeline Plan → 用户确认 → 执行。

替代手动逐阶段触发。Claude 自动判断：走哪些阶段、从哪开始、什么 Tier、跳什么。

---

## 0. 触发

以下任一条件触发智能入口：

1. 用户输入 `/pipeline:go {自然语言任务}` 或 `/pipeline go {任务}`
2. 用户输入任务描述且包含"自动走流水线"/"一键全流程"/"按流程推进"/"go"关键词
3. Claude 检测到新任务但无法确定从哪个阶段开始时，主动提议 `/pipeline:go`

**等效触发词**：`/pipeline:go` `/pipeline go` `/go` `智能入口` `一键全流程`

---

## 1. 五阶段分析流程

```
/pipeline:go "给系数分配加个 Excel 导出功能"
  → Phase 1: 意图分析（taskType / complexity / domain / riskLevel）
  → Phase 2: 产物检测（扫描已有 PRD / Design / Registry / State）
  → Phase 3: 分层映射（Tier 1/2/3）
  → Phase 4: 阶段规划（决定跳/跑哪些阶段 + 起始点）
  → Phase 5: 计划展示 → 👤 确认 → 执行
```

---

## 2. Phase 1：意图分析

Claude 从自然语言中提取结构化意图：

```json
{
  "intent": {
    "taskType": "feature|bugfix|refactor|config|exploration",
    "complexity": "simple|medium|complex",
    "domain": "frontend|backend|fullstack",
    "riskLevel": "low|medium|high|critical",
    "summary": "一句话任务描述"
  }
}
```

### 2.1 taskType 分类规则

| 信号 | taskType |
|------|----------|
| 含 fix/bug/修复/repair/crash/报错/异常 | `bugfix` |
| 含 refactor/重构/清理/restructure/拆分/提取 | `refactor` |
| 含 config/配置/env/环境变量/setting/参数 | `config` |
| 含 explore/探索/PoC/原型/prototype/spike/试试/看看 | `exploration` |
| 含 add/create/新增/build/实现/开发/feature/功能 | `feature` |
| 无明确信号 | `feature`（默认） |

### 2.2 complexity 估算规则

| 信号 | complexity |
|------|------------|
| 单文件、单函数、typo、注释、一行改 | `simple` |
| 2-5 文件、单模块内 | `medium` |
| >5 文件、跨模块、新 schema、新 API、DB 迁移 | `complex` |

当无 git diff 时，从任务描述推断：涉及"新增表"/"新增接口"/"跨模块"→ complex。

### 2.3 domain 判定规则

| 信号 | domain |
|------|--------|
| 任务描述/路径只涉及 frontend/src/、UI、页面、组件 | `frontend` |
| 任务描述/路径只涉及 backend/src/、API、数据库、服务 | `backend` |
| 同时涉及前后端 或 无法判断 | `fullstack` |

### 2.4 riskLevel 判定规则

| 信号 | riskLevel |
|------|-----------|
| 含 auth/权限/鉴权/security/安全/密码/token | `high` |
| 含 money/金额/计费/资金/支付/扣款 | `high` |
| 含 data-delete/删除数据/批量删除/truncate/drop | `high` |
| 含 migration/迁移/数据迁移/schema 变更 | `high` |
| 含 critical/崩溃/P0/阻断/生产事故 | `critical` |
| 含 batch/批量/import/导入/export/导出/全量 | `medium` |
| 无明显风险信号 | `low` |

---

## 3. Phase 2：产物检测

Claude 扫描文件系统判断已有产物：

```
检测项                           → 字段
docs/prd/{module}.md            → prdExists
docs/plans/{module}.md          → designExists
docs/arr/findings/index.json    → arrRegistryExists（匹配 module）
docs/adr/findings/index.json    → adrRegistryExists（匹配 module）
docs/cr/findings/index.json     → crRegistryExists（匹配 module）
docs/pipeline/state-{module}.json → pipelineStateExists + currentStage
```

**module 名推断**：从任务描述中的关键名词提取（"系数分配"→coefficient-allocation，"人员更新"→personnel-update），或扫描 docs/prd/ 目录匹配。

**起始点判定矩阵**：

| prd | design | crReg | state(非DONE) | 起始点 |
|:---:|:------:|:-----:|:------------:|--------|
| N | N | N | N | STAGE_0_RR_GENERATE |
| Y | N | N | N | STAGE_1_ARR_REVIEW |
| Y | Y | N | N | STAGE_3_ADR_REVIEW（若 ARR 已过） |
| Y | Y | Y | N | STAGE_4_DEV（ARR/ADR 已过，开始开发） |
| - | - | - | Y | 从 state.currentStage 断点续跑 |

---

## 4. Phase 3：分层映射

| 条件 | Tier |
|------|------|
| taskType=exploration | Tier 1 |
| taskType=config AND complexity=simple AND riskLevel=low | Tier 1 |
| taskType=bugfix AND complexity=simple AND riskLevel=low AND domain≠fullstack | Tier 1 |
| riskLevel=critical | Tier 3 |
| riskLevel=high AND complexity=complex | Tier 3 |
| complexity=complex AND domain=fullstack | Tier 3 |
| 其余所有情况 | Tier 2 |

**Tier 覆盖规则**：
- Tier 1：Tier 豁免矩阵全 skip（见 `pipeline.md` Section 6），标记 ⚠️ 未经过对抗式审阅
- Tier 2：完整流水线
- Tier 3：完整流水线 + 最高强度 CR

---

## 5. Phase 4：阶段规划

### 5.1 阶段跳过规则（叠加在 Tier 矩阵之上）

| 阶段 | feature | bugfix | refactor | config | exploration |
|------|:-------:|:------:|:--------:|:------:|:-----------:|
| STAGE_0_RR_GENERATE | ✅ | skip* | ✅ | skip | skip |
| STAGE_1_ARR_REVIEW | ✅ | ✅ | skip† | skip | skip |
| STAGE_G1_CONFIRM | ✅ | ✅ | skip† | skip | skip |
| STAGE_2_DR_GENERATE | ✅ | skip | ✅ | skip | skip |
| STAGE_3_ADR_REVIEW | ✅ | ✅ | skip† | skip | skip |
| STAGE_G2_CONFIRM | ✅ | ✅ | skip† | skip | skip |
| STAGE_4_DEV | ✅ | ✅ | ✅ | ✅ | ✅ |
| STAGE_5_CR_REVIEW | ✅ | ✅ | ✅ | ✅(skip‡) | skip‡ |
| STAGE_5_CR_FIX_LOOP | ✅ | ✅ | ✅ | ✅(skip‡) | skip‡ |
| STAGE_G3_CONFIRM | ✅ | ✅ | ✅ | skip‡ | skip‡ |

> \* Bugfix 若已有 PRD 且未变更则 skip RR_GENERATE  
> † Refactor 若纯内部重构（无 API/schema/行为变更）则 skip ARR/ADR；若影响用户可见行为则保留  
> ‡ Tier 1 跳过 CR+G3，标记 ⚠️ 未经过对抗式CR

### 5.2 高危覆盖规则

以下情况**覆盖**跳过规则，强制运行对应阶段：

| 条件 | 强制阶段 |
|------|---------|
| riskLevel=critical | 全阶段不可跳过 |
| taskType=bugfix + riskLevel=high | ADR 不可跳过（可能涉及架构变更） |
| domain=fullstack + 新 API 契约 | ARR + ADR 不可跳过 |

---

## 6. Phase 5：计划展示

### 6.1 PipelinePlan 输出格式

向用户展示以下结构（同时作为 JSON 写入 state 文件的 `pipelinePlan` 字段）：

```
📋 流水线计划：{module}

Tier: Tier2 | 预估耗时: 30-60 min | 起始点: STAGE_4_DEV

阶段规划：
  ✅ STAGE_0_RR_GENERATE  → 跳过（PRD 已存在）
  ✅ STAGE_1_ARR_REVIEW   → 跳过（ARR 已通过）
  ✅ STAGE_G1_CONFIRM     → 跳过（已确认）
  ✅ STAGE_2_DR_GENERATE  → 跳过（设计文档已存在）
  ✅ STAGE_3_ADR_REVIEW   → 跳过（ADR 已通过）
  ✅ STAGE_G2_CONFIRM     → 跳过（已确认）
  ▶️  STAGE_4_DEV          → 实现 Excel 导出功能
  ⏳ STAGE_5_CR_REVIEW    → 四模型 CR + 自动修复闭环
  ⏳ STAGE_G3_CONFIRM     → 用户确认合入

已有产物：
  docs/prd/coefficient-allocation.md
  docs/plans/coefficient-allocation.md
  docs/cr/findings/index.json（coefficient-allocation 条目）

⚠️ 警告：
  - 已有 CR Registry 存在 open P1: F-CA-002~007
  - 本轮修复后可能触发额外的修复循环

是否继续？[Y] 确认 / [M] 修改 / [N] 取消
```

### 6.2 用户操作

| 操作 | 行为 |
|------|------|
| Y / 确认 / 继续 | 写入 state 文件，从 startAt 开始执行 |
| M / 修改 {参数} | 允许修改 tier/startAt/跳过某些阶段 |
| N / 取消 | 不创建 state，不做任何操作 |

### 6.3 确认后动作

用户确认后，Claude 执行：

```
1. 若 state 文件不存在 → 从 template 创建 docs/pipeline/state-{module}.json
2. 若 state 文件已存在且非 DONE → 更新 currentStage 为 startAt
3. 标记所有跳过的阶段 status="skipped"，填写 skipReason
4. 将 PipelinePlan 存入 state.artifacts 或顶层字段
5. 添加 history 记录：IDLE → startAt (trigger="user_confirm")
6. 开始执行 startAt 对应阶段
```

---

## 7. 与显式 `/pipeline` 的关系

| 命令 | 行为 |
|------|------|
| `/pipeline:go "任务"` | 智能分析 → 展示计划 → 确认 → 执行 |
| `/pipeline {module} --tier Tier2` | 跳过分析，直接以指定参数启动 |
| `/pipeline {module} --from STAGE_5_CR_REVIEW` | 显式指定起始阶段 |

显式模式用于用户已明确知道需要什么流程的场景。智能入口是"默认推荐"路径。

---

## 8. 参考文件

| 文件 | 用途 |
|------|------|
| `docs/pipeline/pipeline-go-protocol.md` | 详细协议：分析矩阵、决策树、边界条件 |
| `docs/pipeline/schemas.md` | PipelinePlan JSON Schema |
| `.claude/rules/pipeline.md` | 流水线总规则，Tier 豁免矩阵 |
| `.claude/rules/skill-layered-usage.md` | Tier 1/2/3 定义 |
