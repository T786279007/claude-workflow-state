# 多模型对抗式流水线编排规则

> 关联：`adversarial-rr.md` `adversarial-dr.md` `adversarial-cr.md` `skill-layered-usage.md`
> 设计文档：`docs/plans/2026-06-05-pipeline-orchestration-layer.md`
> Schema：`docs/pipeline/schemas.md`

---

## TL;DR

Tier 2+ 开发使用统一编排层自动推进 ARR→ADR→CR 全流程。Claude 主控检测产物就绪状态自动推进，用户在 G1/G2/G3 三个门禁点确认。状态持久化到 `docs/pipeline/state.json`，支持断点续跑。

---

## 1. 触发

满足以下条件时，Claude 主控自动启动编排层：

1. 用户输入 `/pipeline:go {自然语言任务}` 或 `/pipeline go {任务}` — 智能入口，自动分析意图（详见 `pipeline-go.md`）；或
2. 用户提出 Tier 2+ 功能需求，且包含"开始流水线"/"按流程推进"/"全自动"关键词；或
3. Claude 检测到 `docs/prd/{module}.md` 或 `docs/plans/{module}.md` 就绪且未关联 ARR/ADR Registry；或
4. 用户手动触发：`/pipeline {module} --tier Tier2` 或 `/pipeline {module} --from {stage}`

**豁免**：Tier 1 快速原型、单文件 typo/注释/配置值（< 10 行）。

**智能入口规则**：详见 `.claude/rules/pipeline-go.md` | 协议：`docs/pipeline/pipeline-go-protocol.md`

---

## 2. 流水线阶段

```
IDLE
 → STAGE_0_RR_GENERATE  [✅ Phase 2]       需求自动生成（多模型对抗式）
 → STAGE_1_ARR_REVIEW   [✅ 已有]          需求审阅（3模型）
 → STAGE_G1_CONFIRM     [🆕]               👤 用户确认需求
 → STAGE_2_DR_GENERATE  [✅ Phase 2]       方案自动生成（多模型对抗式）
 → STAGE_3_ADR_REVIEW   [✅ 已有]          方案审阅（3模型）
 → STAGE_G2_CONFIRM     [🆕]               👤 用户确认方案
 → STAGE_4_DEV          [⚠️ 需增强]        TDD 开发
 → STAGE_5_CR_REVIEW    [✅ 已有]          代码审阅（4模型）
 → STAGE_5_CR_FIX_LOOP  [✅ 已有]          自动修复循环
 → STAGE_6_TR_REVIEW    [🆕 Phase 4 待建]  测试审阅
 → STAGE_G3_CONFIRM     [🆕]               👤 用户确认合入
 → DONE
```

**当前可用阶段**：STAGE_0（RR-Generate）/ STAGE_1（ARR）/ STAGE_2（DR-Generate）/ STAGE_3（ADR）/ STAGE_4（DEV 手动）/ STAGE_5+LOOP（CR）。

**待建阶段**（STAGE_6 TR_REVIEW）自动标记 `skipped(pending_implementation)`，不阻塞流水线。

Stage 0 协议：`docs/pipeline/rr-generate-protocol.md` | Prompt：`docs/pipeline/prompts/rr-generate.md`
Stage 2 协议：`docs/pipeline/dr-generate-protocol.md` | Prompt：`docs/pipeline/prompts/dr-generate.md`

**STAGE_4_DEV 模型路由**：DEV 阶段自动检测前后端变更并分发到对应模型（Gemini 前端 / Codex 后端），审阅阶段保持完整多模型覆盖。详见 `.claude/rules/model-routing.md` | 协议：`docs/pipeline/model-routing-protocol.md`

---

## 3. 用户确认门禁

### G1：需求确认
- **触发**：ARR 完毕 + 无 open 🔴
- **展示**：PRD 摘要 + ARR 结果（🔴×N 🟡×M 🔵×K ⚪×J）
- **操作**：确认 → 进入方案生成 / 修改 → 重跑 ARR / 驳回 → 终止

### G2：方案确认
- **触发**：ADR 完毕 + 无 open 🔴
- **展示**：方案摘要 + ADR 结果 + 高风险提示
- **操作**：确认 → 进入开发 / 修改 → 重跑 ADR / 驳回 → 终止

### G3：最终确认
- **触发**：CR 收敛 + TR 通过（如有）
- **展示**：全流程总览 + 代码变更摘要 + 未解决问题
- **操作**：合入 / 驳回

---

## 4. 自动触发规则

| 触发条件 | 动作 |
|---------|------|
| PRD 文件就绪 + 无 ARR Registry | 自动进入 STAGE_1_ARR_REVIEW |
| ARR Registry 就绪 + 无 open 🔴 | 自动进入 STAGE_G1_CONFIRM |
| 设计文档就绪 + 无 ADR Registry | 自动进入 STAGE_3_ADR_REVIEW |
| ADR Registry 就绪 + 无 open 🔴 | 自动进入 STAGE_G2_CONFIRM |
| 代码变更 + 测试通过 + 无 CR Registry | 自动进入 STAGE_5_CR_REVIEW |
| CR 发现 P0/P1 | 自动进入 STAGE_5_CR_FIX_LOOP |
| CR 收敛（无新 P0/P1） | 自动进入 STAGE_6_TR_REVIEW 或 STAGE_G3_CONFIRM |
| Spec 进化检测到 prd_gap | 自动将 STAGE_1_ARR_REVIEW 设为 ready（重开） |
| Spec 进化检测到 design_gap | 自动将 STAGE_3_ADR_REVIEW 设为 ready（重开） |

---

## 5. 状态文件

流水线状态持久化在 `docs/pipeline/state-{module}.json`。

**Claude 主控操作**：
- 启动时 `init` → 从模板创建 state 文件
- 每阶段完成时 `advance(stage, done)` → 更新状态
- 异常时 `degrade` / `fail` → 记录降级/失败
- 会话恢复时 `read state` → 从 `currentStage` 继续
- 回退/取消/跳转 → 详见 Section 8 状态机操作

**新增顶层字段**（v2）：`pipelineStatus`（active/cancelled/completed/archived）、`archivedStages[]`、`history[]`、`specDriftDetected`、`specDriftReport`、`reopenedStages[]`。完整 Schema 见 `docs/pipeline/schemas.md`。

---

## 6. 降级

沿用 ARR/ADR/CR 各自降级规则。编排层额外行为：
- 降级不阻塞流水线
- `degradationLog` 记录降级详情
- 最终报告标注降级警告

---

## 7. 产物清单

| 阶段 | 产物 | 路径 |
|------|------|------|
| RR_GENERATE | PRD | `docs/prd/{module}.md` |
| ARR_REVIEW | ARR Registry | `docs/arr/findings/{date}-{module}-registry.json` |
| DR_GENERATE | 设计文档 | `docs/plans/{module}.md` |
| ADR_REVIEW | ADR Registry | `docs/adr/findings/{date}-{module}-registry.json` |
| DEV | 代码变更 + 测试 | git diff |
| CR_REVIEW | CR Registry | `docs/cr/findings/{date}-{module}-registry.json` |
| CR_FIX_LOOP | FixPackages + Verdicts | `docs/cr/fix-packages/` `docs/cr/verdicts/` |
| TR_REVIEW | TR Registry | `docs/tr/findings/{date}-{module}-registry.json` |
| — | Pipeline 状态 | `docs/pipeline/state-{module}.json` |
| — | 归档清单 | `docs/pipeline/archive/{pipelineId}/manifest.json` |
| — | Spec 漂移报告 | `docs/pipeline/spec-drift-{module}.md` |

---

## 8. 状态机操作

流水线运行中支持三种状态机操作，详见 `.claude/rules/pipeline-state-machine.md`：

| 操作 | 命令 | 行为 |
|------|------|------|
| `back` | `/pipeline back` 或 "回退" | 回退到上一阶段，归档当前阶段产物 |
| `cancel` | `/pipeline cancel` 或 "取消" | 取消整个流水线运行，保留产物 |
| `jump-to` | `/pipeline jump-to <stage>` | 跳转到任意阶段，中间阶段归档 |

### 快速参考

- **back 特殊映射**：CR_FIX_LOOP→CR_REVIEW, G1→ARR_REVIEW, G2→ADR_REVIEW, G3→CR_REVIEW
- **cancel 可恢复**：下次 `/pipeline:go` 同模块时询问是否从断点恢复
- **jump-to 不可直达 DONE**：DONE 只能从 G3 确认后到达
- **归档目录**：`docs/pipeline/archive/{pipelineId}/`
- **产物 Schema**：`docs/pipeline/archive-schema.md`

---

## 9. Spec 进化

CR 发现可通过上溯影响分析反馈到上游文档（PRD/Design），详见 `.claude/rules/spec-evolution.md`：

- **上溯影响分析**：CR 聚合后自动判断每条 Finding 是否揭示 PRD/设计缺口
- **Spec 漂移检测**：DEV 完成后对比代码实现与设计文档
- **历史债务提升**：跨 3 轮仍存在的 historical_debt 自动提升为正式上游 Finding

---

## 10. 参考文件扩展索引

| 新增规则 | 路径 |
|---------|------|
| 智能入口 | `.claude/rules/pipeline-go.md` |
| 状态机 | `.claude/rules/pipeline-state-machine.md` |
| Spec 进化 | `.claude/rules/spec-evolution.md` |
| 模型路由 | `.claude/rules/model-routing.md` |

| 新增协议 | 路径 |
|---------|------|
| Go 协议 | `docs/pipeline/pipeline-go-protocol.md` |
| 归档 Schema | `docs/pipeline/archive-schema.md` |
| Spec 进化协议 | `docs/pipeline/spec-evolution-protocol.md` |
| 路由协议 | `docs/pipeline/model-routing-protocol.md` |
