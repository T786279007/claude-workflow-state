---
description: Spec进化 — CR发现上溯到PRD/Design的反馈链路，含上溯影响分析、Spec漂移检测、历史债务提升
globs: *
alwaysApply: true
inclusion: always
---

# Spec 进化规则

> 关联：`adversarial-cr.md` `adversarial-rr.md` `adversarial-dr.md` `pipeline.md`
> 协议：`docs/pipeline/spec-evolution-protocol.md`
> Schema：`docs/cr/schemas.md` `docs/arr/schemas.md` `docs/adr/schemas.md`（upstreamImpact / upstreamSource）

---

## TL;DR

打通 CR→PRD/Design 的反馈链路。CR 发现系统性问题上溯到需求/设计文档更新，实现"实现反馈→规格进化"的知识积累闭环。

三个机制：
- **上溯影响分析**：CR 聚合后自动判断每条 Finding 是否揭示上游缺口 → 提议重开 ARR/ADR
- **Spec 漂移检测**：DEV 完成后对比代码实现与设计文档 → 发现偏离时提醒
- **历史债务提升**：跨 3 轮 CR 仍存在的 historical_debt → 自动提升为正式 ARR/ADR Finding

---

## 1. 机制 A：上溯影响分析

### 1.1 触发时机

CR 聚合完成后（Registry 写入前），Claude 自动执行上溯影响分析。

### 1.2 分类规则

逐条 CR Finding 分析上游影响：

```
prd_gap（需求缺口）：
  - Finding 揭示用户场景从未在 PRD 中描述
  - Finding 显示验收标准不完整或错误
  - Finding 指出业务逻辑矛盾 PRD 本应发现
  - 典型信号："PRD 未覆盖此场景"/"需求文档未描述此边界"/"AC 缺失导致实现偏差"

design_gap（设计缺口）：
  - Finding 揭示架构/设计未预见此代码结构
  - Finding 显示 API 契约设计与实现不一致
  - Finding 指出数据模型描述不充分
  - 典型信号："设计文档未考虑此数据流"/"API 设计未定义此错误码"/"schema 设计缺字段"

both — 同时涉及需求和设计

none — 纯代码级问题（空检查、单函数缺验证、拼写错误、逻辑错误不源于规格）
```

### 1.3 处理流程

```
对每个 prd_gap / design_gap：

1. 自动生成上游 Finding 提案：
   prd_gap → ARR Finding（R-XX-NNN）
     - severity: P0→requirement_defect, P1→requirement_risk, P2→requirement_suggestion
     - dimension: 从 CR 发现上下文映射到 ARR 五维度
     - upstreamSource.crFindingId: F-XX-NNN
     - upstreamSource.promotedFrom: "new_discovery"

   design_gap → ADR Finding（D-XX-NNN）
     - 同理映射到 ADR 六维度

2. 更新 CR Finding 的 upstreamImpact 字段

3. 汇总所有上溯发现，向用户展示：

   "🔗 上溯影响分析：CR 发现 {N} 个问题需反馈到上游文档

    PRD 缺口（建议重开 ARR）：
      F-CA-003 → R-CA-001：导入场景缺少 Excel 格式校验的验收标准
      F-CA-007 → R-CA-002：批量操作的事务回滚需求未在 PRD 中描述

    设计缺口（建议重开 ADR）：
      F-CA-005 → D-CA-001：导出数据流未在架构设计中体现

    是否将这些发现反馈到上游文档？
    [Y] 全部反馈（重开对应审阅阶段）
    [S] 选择性反馈（逐条确认）
    [N] 跳过，仅记录在 Registry"
```

### 1.4 上游重开

用户确认后：

```
1. 对 prd_gap：
   - STAGE_1_ARR_REVIEW.status → "ready"（重开）
   - STAGE_G1_CONFIRM.status → "pending"
   - state.reopenedStages 追加记录
   - 新 ARR Finding 写入 docs/arr/findings/（追加到现有 Registry 或新建）

2. 对 design_gap：
   - STAGE_3_ADR_REVIEW.status → "ready"（重开）
   - STAGE_G2_CONFIRM.status → "pending"
   - 同理写入 ADR Registry

3. 重开的审阅聚焦于具体缺口（精简模式，非完整重审）：
   - 只审阅受影响的需求/设计段落
   - 不重新审阅已通过的部分
   - 若重审发现新的缺口 → 继续轻量闭环
```

### 1.5 收敛后继续

上游审阅闭环完成后，流水线从当前阶段继续（不退回 DEV）。

---

## 2. 机制 B：Spec 漂移检测

### 2.1 触发时机

DEV 完成后、CR 启动前。

### 2.2 检测算法

```
1. 读取 docs/plans/{module}.md（设计文档）
2. 获取 git diff（代码实现）
3. 逐项对比：

   a. 新增文件检测：
      设计文档未提及的文件/目录 → 标记"未规划的模块"
   
   b. API 契约检测：
      设计文档中的 API 端点列表 vs 实际实现的路由
      多出/缺少 → "API 契约漂移"
   
   c. 数据模型检测：
      设计文档中的 entity/schema vs Prisma schema 或实际数据结构
      字段差异 → "Schema 漂移"
   
   d. 架构决策检测：
      设计文档声明使用的模式/库 vs 实际 import
      不一致 → "技术选型漂移"

4. 生成漂移报告（若检测到漂移）→ docs/pipeline/spec-drift-{module}.md
```

### 2.3 漂移报告格式

```markdown
# Spec 漂移报告：{module}

检测时间：ISO 8601
漂移级别：minor | moderate | major

## 发现

### 1. 未规划的模块
- `backend/src/services/exportHelper.ts` — 设计文档未提及此服务
  建议：补充到设计文档 §3.2 模块设计

### 2. API 契约漂移
- 设计文档列出 `GET /api/coefficients`，实际实现为 `GET /api/v2/coefficients`
  建议：更新设计文档 §4 API 设计

## 建议操作
- [ ] 更新设计文档
- [ ] 记录为有意漂移
- [ ] 继续 CR（标注漂移警告）
```

### 2.4 用户选择

```
漂移检测到后呈现：
  [A] 继续 CR（漂移作为已知信息注入 CR Reviewer prompt）
  [B] 先更新设计文档（暂停流水线，等设计文档更新后重开 ADR）
  [C] 标记为有意漂移（在漂移报告中记录理由，不阻塞流水线）
```

---

## 3. 机制 C：历史债务提升

### 3.1 提升条件

同时满足以下条件时触发：

1. CR Finding.status = `historical_debt`
2. 同一 canonicalFindingId 在 ≥ 3 轮 CR 中出现 或 存在 ≥ 7 天
3. severity = P0 或 P1
4. upstreamImpact.detected = true（经分析有上游影响）

### 3.2 提升流程

```
1. Claude 在 CR 聚合时检测符合条件的 historical_debt

2. 创建上游 Finding：
   - upstreamSource.promotedFrom = "historical_debt"
   - upstreamSource.originalSeverity = 原 CR 严重级
   - 其余同机制 A 的上游 Finding 生成

3. 呈现：
   "📈 历史债务提升建议

   以下 CR 问题已标记为 historical_debt 超过 3 轮，建议提升为正式上游文档更新：

   F-CA-012（P1, 4 轮 CR）— "导入模板校验逻辑未在 PRD 验收标准中体现"
     → 建议创建 R-CA-003（requirement_risk）

   是否提升？[Y] 全部提升 / [S] 选择性 / [N] 暂时保留"
```

### 3.3 提升后

- 原 CR historical_debt 条目的 status 更新为 `promoted_for_upstream_fix`
- 新增的上游 Finding 进入正常的 ARR/ADR 流程
- 上游修复完成后，CR historical_debt 标记为 `resolved_by_upstream`

---

## 4. 新增 Schema 字段汇总

### 4.1 CR Registry 新增（`docs/cr/schemas.md`）

```json
{
  "upstreamImpact": {
    "detected": true,
    "level": "prd_gap|design_gap|both|none",
    "prdFindings": ["R-CA-001"],
    "designFindings": ["D-CA-001"],
    "rationale": "CR 发现导入场景缺少 Excel 格式校验的验收标准，PRD 未覆盖",
    "severity": "P0"
  }
}
```

### 4.2 ARR/ADR Registry 新增（`docs/arr/schemas.md` / `docs/adr/schemas.md`）

```json
{
  "upstreamSource": {
    "crFindingId": "F-CA-003",
    "promotedFrom": "new_discovery|historical_debt|spec_drift",
    "promotedAt": "ISO 8601",
    "originalSeverity": "P1"
  }
}
```

### 4.3 Pipeline State 新增（`docs/pipeline/schemas.md`）

```json
{
  "specDriftDetected": false,
  "specDriftReport": "docs/pipeline/spec-drift-coefficient-allocation.md",
  "reopenedStages": [
    {
      "stage": "STAGE_1_ARR_REVIEW",
      "reopenedAt": "ISO 8601",
      "reason": "CR 发现 PRD 缺口",
      "sourceCrFindingId": "F-CA-003"
    }
  ]
}
```

---

## 5. 与其他规则的交互

| 规则 | 新增内容 |
|------|---------|
| `adversarial-cr.md` | CR 聚合阶段新增"上溯影响分析"步骤；historical_debt 提升触发条件 |
| `adversarial-rr.md` | 新增"CR 来源的重新开启"章节：精简重审模式 |
| `adversarial-dr.md` | 同上 |
| `pipeline.md` | 自动触发规则新增：上溯影响分析检测到 prd_gap → STAGE_1 重开 |

---

## 6. 参考文件

| 文件 | 用途 |
|------|------|
| `docs/pipeline/spec-evolution-protocol.md` | 详细协议：分类算法、漂移检测矩阵 |
| `docs/cr/schemas.md` | upstreamImpact 字段 Schema |
| `docs/arr/schemas.md` | upstreamSource 字段 Schema |
| `docs/adr/schemas.md` | upstreamSource 字段 Schema |
| `docs/pipeline/schemas.md` | specDriftDetected / reopenedStages 字段 Schema |
