---
description: 流水线状态机操作 — back/cancel/jump-to 行为规范，阶段回退/取消/跳转与产物归档
globs: *
alwaysApply: true
inclusion: always
---

# 流水线状态机操作

> 关联：`pipeline.md` `pipeline-go.md`
> Schema：`docs/pipeline/schemas.md`（archivedStages / history / pipelineStatus）
> 归档 Schema：`docs/pipeline/archive-schema.md`

---

## TL;DR

流水线运行中支持三种状态机操作：`back`（回退）、`cancel`（取消）、`jump-to`（跳转）。所有操作自动归档受影响阶段产物。

---

## 0. 触发

以下任一触发状态机操作：

1. 用户输入 `/pipeline back` 或 "回退"/"返回上一步"
2. 用户输入 `/pipeline cancel` 或 "取消流水线"/"终止"
3. 用户输入 `/pipeline jump-to <stage>` 或 "跳到{阶段名}"
4. Claude 在门禁确认时检测到用户驳回 → 自动 back

---

## 1. 新增状态值

在现有状态枚举基础上增加：

| 状态 | 含义 |
|------|------|
| `superseded` | 阶段被 back 或 jump 回退，产物已归档 |
| `cancelled` | 阶段在运行中被 cancel，工作已丢弃 |
| `jumped` | 阶段被 jump-to 跳过（向前跳转时），产物未生成 |

---

## 2. 新增 Pipeline 级字段

在 `state-{module}.json` 顶层增加：

```json
{
  "pipelineStatus": "active|cancelled|completed|archived",
  "archivedStages": [
    {
      "stage": "STAGE_2_DR_GENERATE",
      "archivedAt": "ISO 8601",
      "reason": "back|cancel|jump_over|superseded",
      "archivePath": "docs/pipeline/archive/{pipelineId}/{stage}/"
    }
  ],
  "history": [
    {
      "transition": "IDLE→STAGE_0",
      "timestamp": "ISO 8601",
      "trigger": "auto|user_confirm|back|cancel|jump|..."
    }
  ]
}
```

---

## 3. `back` 操作

### 3.1 前提条件
- `pipelineStatus = "active"`
- `currentStage ≠ IDLE` 且 `currentStage ≠ DONE`
- 存在上一个非 skipped 阶段

### 3.2 行为

```
1. 识别当前阶段 S_cur = state.currentStage
2. 识别目标阶段 S_prev：
   a. 遍历 stages，从 S_cur 向前找第一个 status ≠ "skipped" 的阶段
   b. 特殊映射：
      - 从 STAGE_5_CR_FIX_LOOP back → STAGE_5_CR_REVIEW（不跳过 CR）
      - 从 STAGE_G1_CONFIRM back → STAGE_1_ARR_REVIEW
      - 从 STAGE_G2_CONFIRM back → STAGE_3_ADR_REVIEW
      - 从 STAGE_G3_CONFIRM back → STAGE_5_CR_REVIEW
3. 归档 S_cur 的产物：
   a. 创建目录 docs/pipeline/archive/{pipelineId}/{S_cur}/
   b. 若有产物文件，复制到归档目录
   c. 在原文件追加注释标记（可选）
4. 更新 state：
   a. S_cur.status → "superseded"
   b. 追加 archivedStages 条目：
      { stage: S_cur, archivedAt: now, reason: "back", archivePath: "..." }
   c. currentStage → S_prev
   d. S_prev.status → "ready"（若之前为 done）
   e. history 追加：S_cur→S_prev, trigger="back"
   f. updatedAt → now
5. 输出：
   "◀ 已从 {S_cur} 回退到 {S_prev}
    归档路径：docs/pipeline/archive/{pipelineId}/{S_cur}/
    请重新执行 {S_prev}"
```

### 3.3 边界

| 场景 | 行为 |
|------|------|
| currentStage = IDLE | 拒绝，"流水线尚未开始" |
| currentStage = DONE | 拒绝，"流水线已完成，无法回退。如需重新开始，使用 /pipeline:go" |
| 仅剩 IDLE | 拒绝（同 currentStage=IDLE） |
| 连续 back | 允许，每次归档当前阶段 |

---

## 4. `cancel` 操作

### 4.1 行为

```
1. 设置 pipelineStatus → "cancelled"
2. 遍历 stages：
   - status = "running" → 改为 "cancelled"
   - status = "awaiting_user" → 改为 "cancelled"
   - 其他状态保持不变
3. 创建归档清单：
   docs/pipeline/archive/{pipelineId}/manifest.json
4. 更新 state：
   a. updatedAt → now
   b. history 追加：currentStage→(cancelled), trigger="cancel"
5. 产物保留在原位不删除
6. 输出取消摘要：
   "✕ 流水线已取消
    已完成阶段：{list}
    取消时正在执行：{S_cur}
    产物已保留，可随时查看
    下次启动将使用新的 pipelineId"
```

### 4.2 取消后重启

同一模块再次 `/pipeline:go` 时：
- 检测到旧 state 文件 pipelineStatus="cancelled"
- 询问："发现之前取消的流水线运行（pipelineId: xxx）。[R] 从断点恢复 / [N] 全新开始"
- 选 R → 新 pipelineId，但沿用旧 artifacts 和已完成阶段的产物路径
- 选 N → 完全新建 state 文件

---

## 5. `jump-to` 操作

### 5.1 前提条件
- `pipelineStatus = "active"`
- 目标阶段是有效的阶段枚举值
- 目标阶段 ≠ DONE（DONE 只能从 STAGE_G3_CONFIRM 到达）

### 5.2 向前跳转（jump forward）

```
1. 验证目标阶段 S_target 合法
2. 对于 S_cur 到 S_target 之间（不含 S_target）的每个阶段 S_mid：
   a. 若 S_mid.status ≠ "skipped" 且 ≠ "done"：
      - 若 S_mid 有产物 → 归档
      - S_mid.status → "jumped"
      - 追加 archivedStages：{ stage: S_mid, reason: "jump_over" }
   b. 若 S_mid.status = "done"：
      - 保持不变（已完成的工作不标记为 jumped）
3. currentStage → S_target
4. S_target.status → "ready"
5. history 追加：S_cur→S_target, trigger="jump"
6. 输出：
   "⏭ 已跳至 {S_target}
    跳过的阶段：{list}
    注意：跳过的阶段将标记为 jumped，其对应用门禁视为通过"
```

### 5.3 向后跳转（jump backward）

等同于 back，但可以一次跳过多阶段。行为同 back，归档所有中间阶段。

---

## 6. 归档目录结构

```
docs/pipeline/archive/{pipelineId}/
  ├── manifest.json              # 归档清单
  ├── STAGE_0_RR_GENERATE/       # 被回退的阶段产物
  │   └── prd-draft-v1.md
  ├── STAGE_1_ARR_REVIEW/
  │   └── registry-superseded.json
  └── ...
```

### manifest.json 格式（详见 `docs/pipeline/archive-schema.md`）

```json
{
  "pipelineId": "uuid",
  "module": "coefficient-allocation",
  "archivedAt": "ISO 8601",
  "reason": "back|cancel|jump_over",
  "archivedStages": ["STAGE_2_DR_GENERATE", "STAGE_3_ADR_REVIEW"],
  "artifactMappings": {
    "prd": { "originalPath": "...", "archivedAs": "..." }
  },
  "supersededBy": null
}
```

---

## 7. 与门禁系统的交互

| 操作 | 门禁行为 |
|------|---------|
| back 到审阅阶段 | 该阶段的 gate（G1/G2）重置为 awaiting_user |
| jump-to 跳过 G1/G2/G3 | 门禁标记为"skipped_by_jump"，不阻塞后续 |
| cancel | 所有门禁失效 |
| back 到 DEV 后重跑 | CR 需重新执行（之前 CR Registry 归档） |

---

## 8. 参考文件

| 文件 | 用途 |
|------|------|
| `docs/pipeline/archive-schema.md` | 归档清单 JSON Schema |
| `docs/pipeline/schemas.md` | PipelineState Schema（archivedStages / history / pipelineStatus） |
| `.claude/rules/pipeline.md` | 流水线总规则，触发条件 |
