---
description: 对抗式CR — 分层触发、三阶段模型、四模型强制、自动降级、增量CR、自动化产出
globs: *
alwaysApply: true
inclusion: always
---

# 多模型对抗式 CR 执行规则

> 核心原则：分层触发、证据驱动、人工门禁、修复闭环、可审计可回滚
> 适用模型：Claude、Codex、Gemini、OpenCode
> 实验依据：`docs/plans/cr-fix-verification-loop-design.md`

---

## TL;DR

**触发**：所有 Tier 2+ 功能开发/修改完成后自动触发。仅单文件 typo/注释/配置值（< 10 行）豁免。

**流程**：开发完成 → 强制四模型独立审阅 → Finding Registry → 交叉验证 → P0/P1 自动下发 Codex TDD 修复 → 修复后自动重跑 CR → 循环至无新 P0/P1。P2 记录不阻塞。

**输出**：对话输出逐模型明细表（格式见 `[GUIDE:output-format]`），文件写入 `docs/cr/`（见 `[GATE:products]`），指标追加 `docs/cr/metrics.jsonl`。

**降级**：模型不可用时自动降级（见 `[RULE:degrade]`），活体检测不硬杀。

**参考文件索引**（CR 执行时按需 Read）：
| 文件 | 内容 | 读取时机 |
|------|------|---------|
| `docs/cr/schemas.md` | Finding/FixTask/Verdict JSON Schema | 校验输出时 |
| `docs/cr/output-format-guide.md` | 输出格式模板+列说明+模型观点表+争议记录+验收观点表 | 输出 CR 结果前 |
| `docs/cr/prompt-templates.md` | Reviewer/Aggregator/Fixer/Verdict/ContinueBrief Prompt | 启动 CR 时 |
| `docs/cr/metrics-spec.md` | 七组指标定义+metrics.jsonl 样例 | 合入前写指标时 |
| `docs/cr/report-template.md` | 最终报告模板+Workflow 记录格式 | 合入前写报告时 |

---

## 0. 人工关键词强制触发

扫描用户任务语句，**包含"对抗式CR"（不区分大小写）即立即触发最高强度 CR**。

等价触发：`/对抗式审阅` `/对抗式CR` `/adversarial-cr` `#对抗式审阅` `四模型审阅` `多模型对抗式审阅`

**触发效果**：四模型独立 CR → Finding Registry → 交叉验证 → 人工确认 P0/P1 → 必要时 FixPackage → Codex 修复 → 原发现模型验收 → 新鲜模型复核 → 人工 Review 后合入

**边界**：
1. Finding 必须进 Registry；P0/P1 必须人工确认；P2 只记录
2. 仅确认的新 P0/P1 进 FixPackage
3. Codex 修复不得直合 main；修复后必须模型验收+人工 Review

**无代码上下文**：先要求补充 PR diff / commit / 分支 / 文件 / 代码片段，禁止编造 CR 结果。

---

## 1. 定位与三阶段模型

本方案是 Tier 2+ 所有功能开发/修改的强制质量门禁。仅单文件 typo/注释/配置值修改（< 10 行）可豁免。

### 三阶段模型

```
阶段一：审阅（Review）
  强制四模型 → 独立 CR → Claude 汇总 Finding Registry → 交叉验证 → 人工确认

阶段二：修复（Fix）
  人工确认 P0/P1 → 生成 FixPackage → Codex TDD/准TDD 修复 → 异常时 ContinueBrief 续跑

阶段三：验收（Verify）
  原发现模型验收 → 新鲜模型复核 → PASS/FAIL/PARTIAL/ABORT → 失败时 ReworkBrief 打回 → 收敛合入
```

每个阶段有独立门禁（见 `[GATE:phases]`），阶段间不跳跃。

### 强制闭环循环（🔄）

CR 不是一次性的——它是一个**自动循环直到收敛**的过程：

```
开发完成
  ↓（自动触发，不等人工指令）
阶段一：四模型审阅
  ↓ 发现 P0/P1
  ↓（自动下发 Codex 修复，不等人工指令）
阶段二：Codex TDD 修复
  ↓
阶段三：验收
  ↓ 仍有 P0/P1 或引入新 P0/P1
  ↓（自动重跑 CR，不等人工指令）
阶段一：四模型审阅（仅审阅修复部分 + 新引入风险）
  ↓ 仍有 P0/P1 ...
  ... 循环 ...
  ↓
本轮无新 P0/P1 → 收敛合入
```

**收敛条件**（满足任一即停止循环）：
1. 本轮 CR 无新 P0/P1（仅有 P2 或 historical_debt）
2. 同一 P0 修复失败 2 次 → 转人工决策
3. 同一 P1 修复失败 1 次 → 转人工或降级为 P2

**循环约束**：
- 每轮只审阅修复部分 + 修复可能引入的新风险，不重复审阅已通过的代码
- Codex 修复不等人工"去修复一下"——CR 发现 P0/P1 后 Claude 主控自动生成 FixPackage 并下发
- 循环上限 3 轮（不含首轮），超限升级为人工决策

### 分层定位

| 场景 | 审阅方式 | 模型数 | 进入阶段二+三 |
|------|------|:------:|:------:|
| **🔒 Tier 2+ 功能开发/修改** | 四模型独立 CR → 交叉验证 → Registry | **4** | ❌（见下方触发条件） |
| 低风险（单文件 typo/注释/配置值，< 10 行） | 常规 CI，可跳过 CR | 0 | ❌ |
| `/对抗式审阅` 强制触发 | 四模型 → 交叉验证 | 4 | 仅确认 P0/P1 |
| P0/P1 修复 | 跳过阶段一 | 3+ | ✅ 必入 |

### 进入阶段二+三（D 组）的触发条件

满足任一：①新 P0 ②新 P1+影响核心链路 ③生产事故风险 ④修复跨多个核心文件 ⑤需 Codex 自动修复+验收 ⑥高风险大 diff 且发现 P0/P1 ⑦`/对抗式审阅`+确认新 P0/P1

**高风险类别**（权限/安全/资金/数据删除/批量操作/状态机/迁移）是加权因素，**不单独触发**。

**不触发**：仅 P2、历史技术债、低风险健壮性、测试覆盖增强、协议/文档、needs_more_context、无新 P0/P1 的高风险小 diff、仅关键词但无确认 P0/P1。

### 角色分工

| 角色 | 模型 | 职责 |
|------|------|------|
| 主控 | Claude | 编排、汇总、仲裁、FixPackage、收敛 |
| Reviewer | 四模型 | 独立发现问题 |
| Aggregator | Claude | 合并 Finding → Registry |
| Fixer | Codex | 按 FixTask TDD 修复 |
| Original Finder | 原发现模型 | 验收原问题是否修复 |
| Fresh Eyes | 未参与该问题的模型 | 检查是否引入新问题 |
| Human Reviewer | 人工 | P0/P1、争议、降级、合入判断 |

**禁止**多模型同上下文聊天评审；除争议阶段外保持独立上下文。

---

## 2. 核心原则

1. **分层触发**：不同风险不同强度；`/对抗式审阅` 跳过自动分层
2. **强制四模型（🔒）**：所有 Tier 2+ 功能开发/修改完成后，必须执行 Claude + Codex + Gemini + OpenCode 四模型独立审阅，交叉验证后写入 Finding Registry。0 findings 也要写"本轮 CR 未发现新问题"及自检范围。不得以"低风险"为由跳过。仅单文件 typo/注释/配置值修改（< 10 行）可豁免。四模型全部强制参加，不按业务类型选择性参与。CR 未完成视为功能未完成
3. **证据驱动**：Finding 必须附带描述/位置/证据/严重级/置信度/修复建议，无证据不进修复闭环
4. **多模型互补**：共识=高置信，单模型+强证据=人工复核，单模型+弱证据=needs_more_context，P0/P1 单模型发现必须人工确认
5. **人工门禁**：P0、P1+核心链路、权限/安全/金额/删除/迁移、模型冲突、Codex 超范围、降级豁免
6. **AI 修复不直合 main**：只能独立 diff/分支/PR
7. **自动修复闭环（🔄）**：P0/P1 确认后 Claude 主控自动生成 FixPackage 下发 Codex TDD 修复 → 修复完成后自动重跑对抗式 CR → 仍有 P0/P1 则继续循环 → 直至本轮无新 P0/P1 收敛。Codex 修复不等人手指令。P0 最多 2 次修复失败转人工，P1 最多 1 次
8. **增量优先**：新 session 启动 CR 时，先检索历史 Finding Registry，避免重复发现已知问题（见 `[RULE:incremental-cr]`）
9. **模型观点溯源**：每个阶段都必须保留模型观点来源。不能只输出合并结论，不能写"多模型认为"。必须列出每个模型的观点、证据、严重级、立场及 Claude 最终裁决理由
10. **逐模型明细输出（强制）**：禁止只给汇总摘要。必须按轮次列出：①各模型独立发现 ②每个问题的根因 ③每个问题的修复结果 ④每轮的问题数/修复数/状态汇总。禁止用"多模型共发现 N 个问题"替代逐模型列举
11. **Spec 进化（🔄）**：CR 聚合后自动执行上溯影响分析 — 逐条 Finding 判断是否揭示 PRD/设计缺口，若是则提议创建上游 Finding 并重开 ARR/ADR。CR 发现的系统性问题上溯到需求/设计文档更新。详见 `.claude/rules/spec-evolution.md`

---

## 3. 模型审阅规则

### ⚠️ 全维度无限制审阅（强制）

**每个模型必须对所有维度进行全面审阅，不得因自身长板方向而跳过任何维度。**

审阅维度（每个模型必须全覆盖）：
- 逻辑错误、实现正确性
- 边界条件、异常路径、协议规范
- 数据一致性、数据流、契约一致性
- 权限与安全、金额/计费/状态机风险
- 测试缺失、测试质量
- 生产事故风险
- 代码可维护性、可读性

**禁止行为**：
- ❌ 不得因某问题不在自己"长板方向"内就跳过不报
- ❌ 不得将下表理解为"分工"——那不是分工，是天然优势
- ❌ 不得因"这是 X 模型该看的"而省略任何维度的检查

### 模型长板（仅供参考，不作为审阅范围约束）

下表列出各模型的天然优势方向。**这仅用于交叉验证时理解模型观点的可信度权重，绝不限制各模型的审阅范围。**

| 模型 | 天然长板（非限制） |
|------|-------------------|
| Claude | 业务安全、权限、编排、仲裁 |
| Codex | 实现正确性、修复可行性、测试落地 |
| Gemini | 边界条件、协议规范、异常路径 |
| OpenCode | 数据流、契约一致性、测试质量 |

---

## 4. Finding Registry 与严重级

所有模型发现先进入 Finding Registry，不直接修复。

### JSON Schema（详见 `docs/cr/schemas.md`）

**Reviewer 输出版** — 10 个 required 字段：
`canonicalFindingId` / `severity`(P0\|P1\|P2) / `title` / `description` / `locations[]` / `evidence` / `discoveredBy[]` / `confidence`(confirmed\|debated\|single)

**Registry 完整版** — 在 Reviewer 版基础上增加：
`finalSeverity` / `evidenceSummary` / `sourceFindingIds[]` / `status` / `statusReason` / `introducedByCurrentDiff` / `enterFixLoop` / `humanRequired` / `humanInputType` / `upstreamImpact` / `modelOpinions[]`

**modelOpinions 条目**：`model` / `role`(discoverer\|validator\|dissenter\|verifier\|fresh_eyes\|aggregator) / `stance`(FOUND\|CONFIRM\|REJECT\|UNCERTAIN\|SEVERITY_ADJUST) / `severityOpinion` / `summary` / `evidence` / `locations[]` / `confidence`

分阶段填写：Reviewer 只填精简版（10 字段）；Claude 汇总时补充 `modelOpinions`、`evidenceSummary`、`statusReason`。

### 严重级定义

| 级别 | 含义 | 典型场景 | 处理 |
|------|------|---------|------|
| **P0** | 阻断/立即处理 | 权限绕过、资金错误、数据损坏、安全漏洞、生产事故风险、核心链路不可用 | 人工确认→FixPackage→TDD→原模型验收→新鲜模型复核；不得降级、不得无证据关闭 |
| **P1** | 高优先级 | 核心边界错误、错误处理缺失、可能产生错误数据、重要测试缺失 | 人工确认；影响核心链路时进阶段二+三；普通 P1 进后续计划 |
| **P2** | 一般/优化 | 测试增强、健壮性、协议格式、可维护性、低风险边界 | 不阻断合入、不进阶段二+三、可批量治理 |

### 处理原则

- **多模型共识**：标记 confirmed，P0/P1 优先人工确认
- **单模型独有**：不直接丢弃，P0/P1 必须人工复核，P2 进优化池
- **historical_debt**：不阻断 PR、不进阶段二+三、后续专项治理
- **needs_more_context**：不进阶段二+三、不阻断合入

### 输出格式

> ⚠️ **强制**：输出 CR 结果前，必须 `Read docs/cr/output-format-guide.md` 获取完整格式模板和列说明。
> **例外**：若本轮 0 findings，跳过 Read，直接输出简式声明："本轮 CR 未发现新问题，自检范围：{scope}"。
> **硬检查**：对话历史中若无该文件的成功 Read 记录，禁止输出 CR 报告。若 Read 失败（文件不存在/路径错误）：STOP，输出 `[BLOCKED] 缺少关键参考文件`，要求用户确认。不得以"文件不存在"为由跳过格式要求。

### 输出格式骨架（速查）

以下为最小骨架，完整列说明见 `docs/cr/output-format-guide.md`。

**R{N} 问题明细表**（≤5 列）：`#` `模型`(C/X/G/O + 确认模型) `问题（级别）` `根因（文件:行号）` `修复`(✅⏳📋❌)

**R{N} 模型贡献明细表**（≤6 列）：`模型` `发现` `P0/P1/P2` `确认/驳回` `独有`

**{N}轮CR总览表**（≤5 列）：`轮次` `类型` `发现` `修复` `状态`

### 禁用写法（违反即严重错误）

| 禁用写法 | 必须改为 |
|---------|---------|
| "多模型共发现 N 个问题" | 列出每个模型各发现几个问题（附贡献明细表） |
| "经交叉验证确认 P0×2, P1×5" | 列出每个 P0/P1 的问题+根因+发现模型（附问题明细表） |
| "修复已通过验收" | 列出原发现模型 verdict + 新鲜模型 verdict（附验收观点表） |
| "Codex 修复了 3 个问题" | 逐问题列出修复摘要、涉及文件、AC 自检结果 |
| 省略某模型（如"Gemini 未发现新问题"） | 必须在贡献明细表中列出该模型行，发现数=0 |
| 只输出 JSON 不给人类可读表格 | JSON 写入文件，人类可读表格输出到对话 |
| 表格超过 5 列（终端无法显示） | 合并信息到更少列 |

### 自检清单

Claude 主控在宣布 CR 完成前必须自检：
- [ ] 每轮有 4.1 问题明细表（≤5 列，逐问题标注 [模型·级别]）
- [ ] 每轮有 4.2 模型贡献明细表（≤6 列，含发现数=0 的模型）
- [ ] 全部轮次有 4.3 全流程总览表
- [ ] 无任何禁用写法
- [ ] JSON 产物已写入文件，人类可读表格已在对话中输出
- [ ] **P0/P1 发现附带 Bug 影响分析**（触发场景 / 实际发生的事 / 用户影响），P2 可选

### Bug 影响分析（P0/P1 强制）

每个 P0/P1 级发现必须在表格后逐条展开影响分析段落，格式：

```
### {Finding ID}：{标题}

**触发场景**：描述什么操作/条件下会触发此 bug

**实际发生的事**：用具体数据/时序步骤展示 bug 的执行路径

**用户影响**：用户看到什么异常、数据产生什么后果
```

P2 级由 Claude 判断是否需要。目标：让读者无需阅读源码即可理解每个 bug 的实际危害程度。

---

## 5. FixPackage 与修复规则

### FixTask 关键字段（完整 Schema 见 `docs/cr/schemas.md`）

`id`(FT-NNN) / `priority`(P0\|P1\|P2) / `instructions` / `sourceFindings[]`(F-XX-NNN) / `fixRationale` / `modelConsensus`(discoveredBy/confirmedBy/dissentedBy/uncertainBy) / `acceptanceCriteria[]`(id/description/verifyBy) / `touchedFiles[]` / `affectedModules[]` / `maxRetries`(0-3)

**模型来源追溯**：FixPackage 通过 `sourceFindings`→Finding Registry（含 modelOpinions），`modelConsensus` 提供共识快照，`fixRationale` 记录修复决策理由。

### Codex 修复

| 级别 | 要求 |
|------|------|
| **P0** | 严格 TDD：RED(复现测试) → GREEN(最小修复) → REFACTOR → REGRESSION → OUTPUT(摘要/diff/测试/AC自检)。不允许无测试修复 |
| **P1** | 准 TDD：必须新增或修改测试覆盖核心场景，运行相关测试，输出修复前后验证 |
| **P2** | 不强制 TDD；静态检查/lint/局部测试即可 |

**通用约束**：不扩大范围、不回退无关改动、不修改无关文件。中断时必须输出已完成内容/已产生 diff/已执行测试/剩余工作/阻塞原因/下一步建议，禁止静默失败。

---

## 6. Verdict 验收

P0/P1 修复后：原发现模型验收 + 新鲜模型复核 + Claude 汇总。

### 关键字段（完整 Schema 见 `docs/cr/schemas.md`）

`taskId`(FT-NNN) / `verifiedAt`(ISO 8601) / `verifiedBy[]`(model+role) / `resolution`(PASS\|FAIL\|PARTIAL\|ABORT) / `modelVerdicts[]`(model/role/resolution/evidence/criteriaResults/newIssues) / `criteriaResults[]` / `recommendation`

`modelVerdicts` 每个验收模型独立一条，不得只输出最终合并结论。

### 判定规则

| 判定 | 条件 |
|------|------|
| **PASS** | 核心 AC 全通过，无新 P0 |
| **FAIL** | 核心失败或引入新 P0 |
| **PARTIAL** | 核心通过，边缘可降级 |
| **ABORT** | 环境或模型不可用 |

验收只验证修复正确性，不重新发散 CR。重点检查：①原问题是否修复 ②AC 是否满足 ③测试是否充分 ④是否引入新 P0 ⑤修改范围是否扩大。

---

## 7. 异常恢复

### ReworkBrief（验收 FAIL 时打回）

触发：原问题未修复、核心 AC 未通过、引入新 P0、测试缺失、修复方向错误。

| 优先级 | 最多打回 | 超限 |
|--------|:------:|------|
| P0 | 2 次 | 转人工决策，不允许自动关闭 |
| P1 | 1 次 | 转人工或降级 |
| P2 | — | 不走 ReworkBrief |

ReworkBrief 需包含：失败原因、失败的 AC、建议方案、避免方案、原始 Finding 引用。

### ContinueBrief（Codex 修复异常续跑）

**仅用于修复阶段**，不用于 Reviewer 阶段。适用：Codex goal 超时/error/会话中断/有 diff 无输出/未补跑测试/测试结果不可解析。

**1+1 规则**：ContinueBrief 续跑 1 次 → 仍失败则完整 goal 重试 1 次 → 仍失败转人工。不得无限续跑。

ContinueBrief 必含：`taskId`、`interruptionType`、`lastValidOutput`、`remainingWork`、`originalTask`、`continueInstructions`、`forbiddenActions`。

**forbiddenActions**（不可违反）：
1. 不要从头重做
2. 不要回滚有效 diff
3. 不要扩大范围
4. 不要删除新增测试（除非说明原因）
5. 不要跳过测试
6. 不要无 diff 结束
7. 不要在无 AC 自检情况下宣布完成

---

## 8. 模型可用性自动降级 `[RULE:degrade]`

模型不可用时，Claude 主控自动执行降级，无需等待人工判断。

### 核心原则：活体检测，不硬杀

不对模型设置固定超时死线。通过定期活体检测确认模型状态，只在确认死亡后才降级。

### 活体检测协议

```
检测间隔 = 10 min
每次检测: get_delegation_status(task_id, wait_ms=0)
  返回 status:
    "completed"          → 正常，收集结果
    "failed" / "cancelled" → 确认死亡，进入降级决策
    "running"            → 活着，继续等待

首轮等待: 启动后前 20 min 不触发降级决策（即使已完成模型数足够也等慢模型）

20 min 后: 首次活体检测
  running → 继续等 10 min 后再次检测
  failed/cancelled → 降级决策

30 min 后: 第二次活体检测
  running → 继续等 10 min
  failed/cancelled → 降级决策

40 min 后: 第三次活体检测
  running + 有进展（token消耗/工具调用）      → 继续等待，每 15 min 检测一次
  running + 无进展（停滞 > 15 min）            → 视为僵死，降级决策
  failed/cancelled                             → 降级决策

超过 60 min 且无进展 → 强制降级，标记可能死循环
```

### Reviewer 降级决策

优先级从高到低：
```
≥3 完成 + 慢模型 running → 直接汇总，不等慢模型。慢模型完成后结果单独追加（保留有效性，不丢弃）

=2 完成 + running        → 汇总，Registry 标注"等待 {model} 追加审阅"
                            30 min 内完成 → 合并到 Registry
                            超 30 min 或死亡 → Claude 补审缺失视角

=2 完成 + failed          → 汇总，Claude 补审该模型视角，Registry 标注"主控补偿审阅"

=1 完成 + running         → 继续等，至少到 30 min 标记
                            仍仅 1 个 → Claude 接管剩余视角

≤1 完成 + failed          → Claude 独立完成全视角审阅，标记"全降级CR"
                            后续 CR 对该场景自动增加 1 个冗余模型
```

### Fixer 降级（Codex 不可用）

```
修复阶段 20 min 活体检测:
  running + 有进展        → 继续等待
  running + 无进展(>15min) → ContinueBrief
  failed/cancelled        → ContinueBrief

ContinueBrief 续跑 20 min 检测:
  续跑成功 → 进入阶段三验收
  续跑失败 → 完整 goal 重试 1 次
    重试成功 → 进入阶段三验收
    重试失败 → Claude 生成手动修复建议，标记 failed_needs_human
```

### Verifier 降级（验收模型不可用）

```
20 min 活体检测:
  任一模型 PASS + 另一未完成:
    running + 有进展            → 继续等 10 min
    running + 无进展或 failed    → Claude 替代验收，标记"主控代验"
  双模型均不可用 → Claude 独立验收，标记"全降级验收"
```

### 降级记录

降级信息写入 `docs/cr/metrics.jsonl` 的 `degradation` 字段（结构见 `docs/cr/metrics-spec.md`）。

---

## 9. 阶段门禁 `[GATE:phases]`

每个阶段结束时，Claude 主控自动写入对应产物文件（见 `[GATE:products]`）。

### 9.1 阶段一：进入 Finding Registry
- [ ] 模型输出结构化，Finding 通过 Reviewer 输出版 Schema 校验
- [ ] P0/P1 有明确影响说明
- [ ] 交叉验证完成，每个 Finding 的 `modelOpinions` 已填入
- [ ] 争议 Finding 有完整争议记录
- [ ] 🔗 **上溯影响分析**：逐条 Finding 判定 prd_gap / design_gap / none（详见 `.claude/rules/spec-evolution.md`）
- [ ] 🔗 若有上溯发现 → 展示用户确认 → 重开 ARR/ADR（若确认）
- [ ] 🔗 检查历史债务提升条件（跨 3 轮 P0/P1 historical_debt）
- [ ] 🤖 自动写入 `docs/cr/findings/YYYY-MM-DD-{module}-registry.json`
- [ ] 🤖 自动更新 `docs/cr/findings/index.json`
- [ ] 已 Read `docs/cr/output-format-guide.md`（输出前检查）

### 9.2 DEV→CR：Spec 漂移检测
- [ ] 读取设计文档（docs/plans/{module}.md）
- [ ] 对比 git diff 实现 vs 设计文档
- [ ] 漂移时生成 `docs/pipeline/spec-drift-{module}.md`
- [ ] 漂移信息注入 CR Reviewer prompt（作为已知背景）

### 9.3 阶段二：进入修复
- [ ] 人工确认 true_positive，finalSeverity P0 或 P1
- [ ] introducedByCurrentDiff=true 或人工确认必须立即修复
- [ ] FixTask 通过 Schema 校验，`modelConsensus` 和 `fixRationale` 已填写
- [ ] 🤖 自动写入 `docs/cr/fix-packages/{fixPackageId}.json`

### 9.4 阶段二→三：修复进入验收
- [ ] 修复 diff 非空，P0/P1 已新增或修改测试
- [ ] 测试结果可解析，每条 AC 有自检
- [ ] 异常时 ContinueBrief 已归档
- [ ] Codex 修复 diff 已保存为 `.patch` 文件

### 9.5 阶段三：验收通过
- [ ] Verdict 通过 Schema 校验，`modelVerdicts` 已填入（每个验收模型独立一条）
- [ ] 核心 AC 全 PASS，无新 P0
- [ ] 原发现模型 PASS，必要时新鲜模型 PASS
- [ ] 测试通过，修改范围未扩大
- [ ] 🤖 自动写入 `docs/cr/verdicts/{taskId}-verdict.json`

### 9.6 合入
- [ ] AI 修复独立 diff/PR，人工 Review 完成
- [ ] CI 通过，P0 全关闭，P1 有结论，P2/historical_debt 已记录
- [ ] CR 最终报告已写入 `docs/cr/reports/`（Read `docs/cr/report-template.md` 获取模板）
- [ ] 🤖 自动追加 `docs/cr/metrics.jsonl`（字段见 `docs/cr/metrics-spec.md`）
- [ ] 🤖 自动追加 `0_AGENT_WORKFLOW.md` CR 短记录

---

## 10. Prompt 模板 `[REF:prompts]`

> 详见 `docs/cr/prompt-templates.md`。
> ⚠️ 启动 CR 前必须 Read 该文件获取标准 Prompt，下发给各 Reviewer 模型时使用。

---

## 11. 增量 CR 与冷启动 `[RULE:incremental-cr]`

### 问题
新 session 启动 CR 时重复发现已知问题（特别是 historical_debt），浪费审阅资源。

### 冷启动流程

每次 CR 启动前，Claude 主控自动执行：

```
1. Read docs/cr/findings/index.json
   ├─ 不存在 → 首次 CR，全量审阅
   └─ 存在 → 匹配当前 diff 涉及的模块和文件

2. 加载匹配的历史 Registry 文件（最近 3 次）
   → 提取 historical_debt 和 open P0/P1 列表
   → 注入 Reviewer prompt 的"已知背景"段落

3. CR 完成后：
   → Write 新 Registry 到 docs/cr/findings/YYYY-MM-DD-{module}-registry.json
   → Write 更新 docs/cr/findings/index.json
   → 用 canonicalFindingId 去重，同一 finding 保留最新状态
```

### Reviewer 冷启动 Prompt 追加（如有历史 Registry）

```
## 已知背景（历史 Finding Registry 摘要）
以下问题已在之前 CR 中被发现并标记，无需重复报告：
{historical_debt_summary}

请专注于本次 diff 新增或加重的问题。
```

### 适用范围

| 场景 | 是否使用增量 |
|------|:--:|
| 同模块首次 CR | ❌ 全量 |
| 同模块后续 CR（< 7 天间隔） | ✅ 加载历史 Registry |
| 跨模块大改动 | ❌ 全量 |
| `/对抗式审阅` 强制触发 | ✅ 加载历史 Registry（但不禁用全量视角） |
| historical_debt 专项治理 | ❌ 全量 |

### Registry 存储约定

```
docs/cr/findings/
├── YYYY-MM-DD-{module}-registry.json
└── index.json
```

`index.json` 结构：
```json
{
  "modules": {
    "{moduleName}": {
      "lastCR": "2026-06-03",
      "files": ["file1.ts", "file2.tsx"],
      "openP0": ["F-SE-001"],
      "openP1": ["F-SE-002"],
      "historicalDebt": ["F-SE-004"]
    }
  }
}
```

---

## 12. 指标体系 `[REF:metrics]`

> 详见 `docs/cr/metrics-spec.md`（七组指标完整定义 + metrics.jsonl 样例 + degradation 结构）。
> 合入前写入 `docs/cr/metrics.jsonl` 时，参考该文件确保字段完整。

---

## 13. 自动化产出 `[GATE:products]`

以下产物由 Claude 主控在各阶段自动写入。缺少任一产物文件视为该阶段未完成。

### 产物清单

| 产物 | 触发时机 | 路径 |
|------|---------|------|
| Finding Registry | 阶段一完成 | `docs/cr/findings/YYYY-MM-DD-{module}-registry.json` |
| Registry 索引 | 阶段一完成 | `docs/cr/findings/index.json` |
| FixPackage | 阶段二开始 | `docs/cr/fix-packages/{fixPackageId}.json` |
| ContinueBrief（如有） | Codex 异常时 | `docs/cr/continue-briefs/YYYY-MM-DD-{taskId}.json` |
| ReworkBrief（如有） | 验收 FAIL 时 | `docs/cr/rework-briefs/YYYY-MM-DD-{taskId}.json` |
| Verdict | 阶段三完成 | `docs/cr/verdicts/{taskId}-verdict.json` |
| Fix Diff | Codex 修复完成 | `docs/cr/diffs/{taskId}.patch` |
| CR 最终报告 | 合入前 | `docs/cr/reports/YYYY-MM-DD-{module}-report.md` |
| 指标行 | 合入前 | `docs/cr/metrics.jsonl`（追加一行） |
| Workflow 短记录 | 合入前 | `0_AGENT_WORKFLOW.md`（追加） |

### 自动化执行规则

1. **Write 前先检查目录**：如 `docs/cr/findings/` 不存在，Claude 自动 `mkdir -p`
2. **index.json 增量更新**：不覆盖整个文件，只更新当前模块条目
3. **metrics.jsonl 追加**：使用 `>>` 追加，不覆盖历史行
4. **Registry 去重**：写入前用 `canonicalFindingId` 与历史 Registry 对比，同一 ID 更新而非重复
5. **失败不跳过**：写入失败时记录错误并重试一次；仍失败则标记到 metrics 的 `degradation` 字段

### 预写入门禁（Pre-Write Gate）

在 Claude 主控向 `0_AGENT_WORKFLOW.md` 写入"开发完成"记录前，必须自检以下算法。**此门禁由 `scripts/hooks/pre-write-cr-gate.sh` 技术强制兜底。**

```
write "开发完成" → gate check:
  ├─ 内容含 Tier 1 / ⚠️ 豁免标记？ → YES → ✅ 放行
  ├─ docs/pipeline/state-{module}.json 存在且 STAGE_5_CR_REVIEW = done？ → YES → ✅ 放行
  ├─ docs/cr/findings/index.json 存在且包含当前模块且 lastCR = 今日？ → YES → ✅ 放行
  ├─ 有代码变更但无 CR 匹配？ → YES → ❌ BLOCKED（这正是违规场景）
  └─ 无变更文件可检测 → ⚠️ WARN 但放行（避免误杀）
```

**此门禁是硬性要求，不等人工提醒。违反此门禁的"开发完成"记录视为无效。**

### 自动化门禁

```
阶段一→二：docs/cr/findings/index.json 存在且包含当前模块条目
阶段二→三：docs/cr/fix-packages/{id}.json 存在且通过 Schema 校验
阶段三→合入：docs/cr/verdicts/{id}-verdict.json 存在且通过 Schema 校验
合入前：docs/cr/reports/ 下存在当天报告
合入前：docs/cr/metrics.jsonl 最新行日期为今天
```

---

## 14. 行为准则

### 基本准则

1. 所有 Tier 2+ PR 默认四模型；仅单文件 typo/注释/配置值（< 10 行）可豁免
2. `/对抗式审阅` 关键词触发时跳过豁免，强制最高强度 CR
3. 不对所有 Finding 自动修复
4. 不把历史技术债作为默认阻断项
5. 不把高风险小 diff 默认送阶段二+三
6. 不因单模型发现就丢弃
7. 不因共识率低否定多模型价值
8. ContinueBrief 只用于修复阶段，不用于 Reviewer
9. Codex 不得无限续跑、不得直合 main
10. 模型结论不替代人工最终判断
11. 多模型不得同上下文开放式聊天评审
12. 无代码上下文不得编造 CR 结果
13. 新 CR session 必须先检索历史 Registry，避免重复发现
14. 模型超时/不可用时自动降级，不等人工指令
15. 每阶段结束自动写入产物文件，缺文件=未完成
16. 指标行和 workflow 短记录自动追加，不跳过

### 模型观点透明原则

17. 不允许只输出合并结论而隐藏模型来源
18. 不允许写"多模型认为"但不列出具体模型
19. 每个 Finding 必须能追溯到发现模型
20. 每个验证意见必须能追溯到验证模型
21. 每个修复验收结论必须能追溯到验收模型
22. 反对意见和不确定意见必须保留，不得丢弃
23. Claude 最终裁决必须说明采纳和不采纳原因
24. 最终报告必须包含模型观点汇总表

### 逐模型明细输出原则

25. 禁止只给汇总摘要——每轮 CR 必须输出问题明细表
26. 禁止省略模型贡献——贡献明细表必须包含所有模型（含发现数=0）
27. 禁止省略跨轮总览——多轮 CR 必须输出全流程总览表
28. 人类必须能从输出中还原完整链路：哪个模型在哪个阶段→发现/确认/反对了什么→修复/验收结果
29. "模型未发现新问题"不是省略贡献明细表的理由
30. JSON 产物写入文件，人类可读表格输出到对话——两者不可互相替代
31. **开发完成即触发 CR**：不等人工说"审阅一下"。宣称开发完成前必须先跑 CR
32. **CR 出 P0/P1 即下发修复**：Claude 主控自动生成 FixPackage 下发 Codex，不等人工说"去修复"
33. **修复完成即重跑 CR**：Codex 修复验收后自动重跑，审阅修复部分+新引入风险，直至收敛
34. **循环至收敛**：CR→修复→CR→修复→...→本轮无新 P0/P1。不因"差不多修完了"而跳过重审

---

## 15. 最终报告 `[REF:report]`

> 详见 `docs/cr/report-template.md`（模型观点汇总模板 + 产物门禁 + Workflow 记录格式）。
> ⚠️ 合入前必须 Read 该文件，按模板写入 `docs/cr/reports/YYYY-MM-DD-{module}-report.md`。
