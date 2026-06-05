# 多模型对抗式设计审阅（ADR）

> 核心原则：设计阶段拦截 > 实现阶段修复 | 三模型独立审阅 | 轻量闭环 | 与 CR 互补
> 适用模型：Claude、Gemini、OpenCode
> 方案设计：`docs/plans/2026-06-04-adversarial-design-review.md`

---

## TL;DR

**触发**：构思阶段 Claude 产出设计草稿后自动触发 Gemini+OpenCode 轻量审阅；Tier 2+ 设计文档（`docs/plans/*.md`）完成后自动触发三模型正式审阅。仅单页面 UI、纯样式、单文件配置值（< 30 行预期代码改动）可豁免。

**流程**：设计文档完成 → 三模型独立审阅 → Design Finding Registry → 仅🔴缺陷修复+验收。🟡🟡🔵⚪ 仅记录不强制。

**模型**：Claude + Gemini + OpenCode（三模型强制）。Codex 不参与——设计阶段无代码可验证。

**输出**：对话输出逐模型明细表，文件写入 `docs/adr/`，指标追加 `docs/adr/metrics.jsonl`。

**参考文件索引**（ADR 执行时按需 Read）：
| 文件 | 内容 | 读取时机 |
|------|------|---------|
| `docs/adr/schemas.md` | Finding/Verdict JSON Schema | 校验输出时 |
| `docs/adr/output-format-guide.md` | 输出格式模板 | 输出 ADR 结果前 |
| `docs/adr/prompt-templates.md` | Reviewer/Aggregator/Verdict Prompt | 启动 ADR 时 |
| `docs/adr/metrics-spec.md` | 指标定义+metrics.jsonl 样例 | 合入前写指标时 |
| `docs/adr/report-template.md` | 报告模板 | 合入前写报告时 |

---

## 0. 人工关键词强制触发

扫描用户任务语句，包含"对抗式设计审阅""ADR""设计审阅""方案审阅""设计方案"（不区分大小写）即强制触发最高强度 ADR。

等价触发：`/对抗式设计审阅` `/ADR` `/设计审阅` `/设计方案` `/design-review`

**无设计文档上下文**：先要求补充设计文档路径或内容，禁止编造 ADR 结果。

---

## 1. 定位与两阶段模型

ADR 是 Tier 2+ 所有功能设计方案的强制质量门禁，在"设计完成→开始编码"之间插入。

### 两阶段触发

| 阶段 | 触发 | 模型 | 强制 | 产物 |
|------|------|------|:----:|------|
| **构思阶段**（自动） | Claude 产出设计方案草稿后自动触发 | Gemini + OpenCode | ✅ | 轻量反馈（对话记录即可） |
| **正式审阅**（强制） | 设计文档写入后自动触发 | 三模型（C+G+O） | ✅ | Design Finding Registry 等（见 `[GATE:products]`） |

### 构思阶段自动触发流程

```
用户提出功能需求
  ↓
Claude 分析需求、探索上下文、形成设计方案草稿
  ↓ 自动触发（不等人工指令）
Gemini + OpenCode 并行审阅设计方案草稿
  → 各自独立输出：架构风险 / 边界遗漏 / 数据流问题 / 技术选型建议
  ↓
Claude 读取两模型反馈 → 整合改进 → 输出最终设计方案
  ↓
设计文档写入 docs/plans/
  ↓ 自动触发
正式审阅（阶段一→二→三）
```

**构思阶段规则**：
- 不强制六维度全覆盖（聚焦明显问题即可）
- 不要求结构化 Schema 输出（自然语言反馈即可）
- 不生成 Registry（正式产物在下一阶段）
- 不进入修复闭环（反馈直接融入设计稿）
- 不触发降级规则（两模型并行，都不可用时跳过，Claude 独立完成设计）

### 正式审阅流程

```
设计文档完成（docs/plans/*.md）
  ↓ 自动触发
阶段一：三模型独立审阅 → Claude 汇总 Design Finding Registry
  ↓ 有🔴设计缺陷
  ↓ 仅🔴进入修复
阶段二：设计者修改设计文档
  ↓
阶段三：原发现模型验收 → Claude 确认关闭
  ↓ 无新🔴 → 收敛
进入开发阶段（writing-plans → TDD → 对抗式CR）
```

### 豁免条件

仅以下场景可跳过 ADR（需在设计文档标记 `⚠️ 未经过对抗式设计审阅`）：
- 单页面 UI 调整（纯视觉，无逻辑变更）
- 纯样式修改
- 单文件配置值变更（< 30 行预期代码改动）
- Tier 1 快速原型

### 与对抗式 CR 的关系

```
        设计阶段                    实现阶段
    ┌──────────────┐          ┌──────────────┐
    │   ADR        │    →     │   CR         │
    │   审阅设计方案 │          │   审阅代码实现 │
    │   3 模型      │          │   4 模型      │
    │   6 维度      │          │   7 维度      │
    │   轻量闭环    │          │   完整闭环    │
    └──────────────┘          └──────────────┘
```

ADR 不等于 CR，也不替代 CR——两者审阅不同对象，在不同阶段发挥作用。完全的设计→实现质量覆盖要求两者都通过。

---

## 2. 核心原则

1. **设计优先拦截**：设计缺陷在设计阶段修复的成本远低于实现后返工
2. **三模型强制（🔒）**：所有 Tier 2+ 设计文档完成后，必须执行 Claude + Gemini + OpenCode 三模型独立审阅。0 findings 也要写"本轮 ADR 未发现新问题"及自检范围
3. **证据驱动**：Finding 必须附带设计文档中的具体段落引用，无证据不进闭环
4. **轻量闭环**：仅🔴设计缺陷进入修复+验收；🟡🟡🔵⚪ 由设计者自行判断是否采纳
5. **人工门禁**：🔴缺陷需要设计者确认修改或明确记录不采纳理由；设计权衡争议由设计者最终决定
6. **增量优先**：新 session 启动 ADR 时，先检索历史 Design Finding Registry，避免重复发现
7. **模型观点溯源**：每个 Finding 必须能追溯到发现模型；反对/不确定意见必须保留；Claude 裁决须说明理由
8. **逐模型明细输出**：禁止只给汇总摘要——每轮 ADR 必须输出问题明细表 + 模型贡献明细表

---

## 3. 模型审阅规则

### ⚠️ 全维度无限制审阅（强制）

每个模型必须对所有六个维度进行独立审阅，不得因自身长板方向跳过任何维度。

### 审阅维度（每个模型必须全覆盖）

| # | 维度 | 关注点 |
|---|------|--------|
| 1 | **架构合理性** | 模块划分、耦合度、扩展性、是否符合现有架构模式 |
| 2 | **技术选型** | 是否有更优替代、是否与现有技术栈一致、是否引入不必要复杂度 |
| 3 | **风险评估** | 数据一致性、性能瓶颈、安全攻击面、并发问题、单点故障 |
| 4 | **可行性** | 是否可落地、边界条件是否考虑、时间估算是否现实、依赖是否就绪 |
| 5 | **需求对齐** | 是否完整覆盖需求、是否有过度设计或范围蔓延、验收标准是否明确 |
| 6 | **现有系统兼容** | 是否与已有模块冲突、DB schema 变更是否安全、API 契约是否兼容 |

### 模型长板（仅供参考，不作为审阅范围约束）

| 模型 | 天然长板（非限制） |
|------|-------------------|
| Claude | 架构合理性、需求对齐、安全风险 |
| Gemini | 边界条件、异常路径、风险评估 |
| OpenCode | 数据流、契约一致性、现有系统兼容 |

**禁止行为**：
- ❌ 不得因"这不是我的专长方向"而跳过任何维度
- ❌ 不得将上表理解为分工——那是天然优势，不是审阅边界
- ❌ 不得输出"方案看起来没问题"这种无证据的通过

---

## 4. Design Finding Registry 与严重级

### 严重级定义（设计专属）

| 级别 | 含义 | 典型场景 | 处理 |
|------|------|---------|------|
| 🔴 **设计缺陷** | 方案有硬伤，按此设计实现会导致返工或事故 | 架构决策与现有系统冲突、遗漏关键数据一致性保障、技术选型不可行、安全漏洞未考虑 | **必须修改** → 设计者修订 → 原发现模型验收 |
| 🟡 **设计风险** | 方案存在风险点，建议调整但不强制 | 模块耦合度偏高、性能预估缺少量化依据、时间线偏乐观 | 设计者自行判断，不强制验收 |
| 🔵 **设计建议** | 有更优方案或可优化点 | 可考虑替代技术、模块可进一步拆分、命名/组织方式改进 | 设计者自行判断 |
| ⚪ **遗漏项** | 方案未覆盖但应该考虑的点 | 未描述错误处理策略、未考虑某边界用户场景、缺少回滚方案 | 设计者补充，不强制验收 |

### Reviewer 输出版 Schema（详见 `docs/adr/schemas.md`）

5 个 required 字段：`canonicalFindingId`(D-XX-NNN) / `severity`(design_defect\|design_risk\|design_suggestion\|omission) / `dimension` / `title` / `description` / `evidence` / `discoveredBy[]` / `confidence`

**与 CR 的关键差异**：前缀 `D-` 非 `F-`、新增 `dimension` 字段、新增 `suggestion` 字段（改进方向）、`severity` 为设计专属分类

### Registry 完整版（Claude 汇总后）

在 Reviewer 版基础上增加：`modelOpinions[]`、`finalSeverity`、`status`、`statusReason`、`fixAction`（仅🔴）

`modelOpinions` 条目同 CR 结构：`model` / `role`(discoverer\|validator\|dissenter) / `stance`(FOUND\|CONFIRM\|REJECT\|UNCERTAIN) / `severityOpinion` / `summary` / `evidence`

### 处理原则

- **多模型共识**：标记 confirmed，🔴优先处理
- **单模型独有**：不丢弃，🔴/🟡需人工评估，🔵/⚪进建议池
- **historical_debt**：不阻断合入、不进闭环、后续专项治理
- **设计权衡**：当模型间在同一个问题上出现 FOUND vs REJECT 时，不简单多数投票，由设计者根据实际约束做最终判断

---

## 5. 阶段一：审阅

### 流程

```
1. Claude 主控 Read 设计文档全文
2. 为 Gemini 和 OpenCode 各准备一份 Reviewer Prompt
   → 含：设计文档全文 + 六维度审阅要求 + 输出 Schema（Read docs/adr/prompt-templates.md）
3. 并行下发 Gemini + OpenCode（独立上下文，不互相参考对方输出）
4. Claude 同步独立审阅（不参考其他模型结果）
5. 三模型输出收集完毕 → Claude 汇总 → 交叉验证 → Design Finding Registry
```

### Reviewer 执行约束

- 独立上下文，不得参考其他模型结果
- 所有 Finding 通过 Reviewer Schema 校验
- 不得输出风格建议、不得重写设计文档
- 只输出有证据的发现，不编造
- 设计权衡类争议必须标注"这是权衡而非缺陷"，不要强行分类为缺陷

### Claude 汇总

```
1. 读取三模型 Reviewer 输出
2. 合并重复（同维度+同根因=同 Finding）→ 保留 discoveredBy 数组
3. 交叉验证：每个 Finding 汇总模型意见到 modelOpinions
4. 判定 status：confirmed / rejected / needs_more_context / historical_debt
5. 🔴缺陷标注 fixAction（建议修改方向）
6. 生成 Design Finding Registry（通过完整版 Schema 校验）
```

### 阶段一门禁

- [ ] 三模型输出结构化，Finding 通过 Reviewer Schema 校验
- [ ] 🔴缺陷有明确影响说明和改进方向
- [ ] 交叉验证完成，每个 Finding 的 `modelOpinions` 已填入
- [ ] 争议 Finding 有完整争议记录
- [ ] 🤖 自动写入 `docs/adr/findings/YYYY-MM-DD-{module}-registry.json`
- [ ] 🤖 自动更新 `docs/adr/findings/index.json`
- [ ] 已 Read `docs/adr/output-format-guide.md`（输出前检查）

---

## 6. 阶段二：修复（仅🔴）

### 触发条件

仅当 Registry 中存在 `status=confirmed` 且 `severity=design_defect`（🔴）的 Finding 时进入阶段二。

🟡🟡🔵⚪ 不进入阶段二。设计者自行判断是否采纳，不强制验收。

### 修复方式

设计者修改设计文档，逐条响应🔴缺陷：
- 修正被指出的设计问题；或
- 明确记录"不采纳"及理由（如设计权衡、业务约束）

**与 CR 的差异**：
- ❌ 不生成 FixPackage（设计修改不需要结构化任务拆解）
- ❌ 不由 Codex 执行（设计阶段无代码）
- ✅ 设计者手动修改文档，完成后告知 Claude 主控进入阶段三

### 阶段二门禁

- [ ] 每个🔴缺陷在设计文档中有对应修改或明确的不采纳理由
- [ ] 修改后的设计文档已保存

---

## 7. 阶段三：验收（仅🔴）

### 流程

```
1. Claude 读取修改后的设计文档
2. 逐条检查🔴缺陷是否修复
3. 如果其他模型是原发现者，也参与验收
4. Claude 汇总验收结论
5. 🔴全 PASS 或设计者明确不采纳 → 收敛，进入开发阶段
6. 仍有未修复的🔴 → 通知设计者（不设重试上限，由设计者决定）
```

### 验收判定

| 判定 | 条件 |
|------|------|
| **PASS** | 🔴缺陷在设计文档中已修正，修正方案合理 |
| **FAIL** | 🔴缺陷未修正或修正方案有新的硬伤 |
| **PARTIAL** | 部分修正，剩余问题可降级为🟡或🔵 |

**与 CR 验收的关键差异**：
- ❌ 不需要新鲜模型复核（设计修改不引入"新 bug"，只需确认已修正）
- ❌ 不循环重审（仅一次性验收）
- ❌ FAIL 后不生成 ReworkBrief（通知设计者继续，不设自动打回）

### 阶段三门禁

- [ ] 每个🔴 finding 的验收 Verdict 通过 Schema 校验（见 `docs/adr/schemas.md`）
- [ ] 🔴全部 PASS 或设计者明确记录不采纳理由
- [ ] 🤖 自动写入 `docs/adr/verdicts/{findingId}-verdict.json`

---

## 8. 模型可用性自动降级 `[RULE:degrade]`

对标 CR 的活体检测协议，适配三模型。

### Reviewer 降级

```
≥2 完成 + 慢模型 running → 直接汇总，不等慢模型。慢模型结果单独追加

=1 完成 + running      → 继续等到 20 min 标记，仍仅 1 个 → Claude 补审缺失视角

=1 完成 + failed        → 汇总，Claude 补审

全 failed               → Claude 独立完成全视角审阅，标记"全降级 DR"
```

### 降级记录

写入 `docs/adr/metrics.jsonl` 的 `degradation` 字段。

---

## 9. 增量 ADR `[RULE:incremental-dr]`

对标 CR 的冷启动流程：

```
1. Read docs/adr/findings/index.json
   ├─ 不存在 → 首次 ADR，全量审阅
   └─ 存在 → 加载历史 Registry（最近 3 次）→ 注入 Reviewer prompt 的"已知背景"

2. ADR 完成后 → Write 新 Registry + Update index.json
```

---

## 10. 自动化产出 `[GATE:products]`

| 产物 | 触发时机 | 路径 |
|------|---------|------|
| Design Finding Registry | 阶段一完成 | `docs/adr/findings/YYYY-MM-DD-{module}-registry.json` |
| Registry 索引 | 阶段一完成 | `docs/adr/findings/index.json` |
| Verdict（仅🔴） | 阶段三完成 | `docs/adr/verdicts/{findingId}-verdict.json` |
| ADR 最终报告 | 合入前 | `docs/adr/reports/YYYY-MM-DD-{module}-report.md` |
| 指标行 | 合入前 | `docs/adr/metrics.jsonl`（追加一行） |
| Workflow 短记录 | 合入前 | `0_AGENT_WORKFLOW.md`（追加） |

### 自动化门禁

```
阶段一→二：docs/adr/findings/index.json 存在且包含当前模块条目
阶段二→三：设计文档已修改（git diff 非空）
阶段三→合入：每个🔴 有 verdict 文件 或 设计者不采纳记录
```

---

## 11. 输出格式

> ⚠️ 强制：输出 ADR 结果前，必须 `Read docs/adr/output-format-guide.md` 获取完整格式模板。
> 硬检查：对话历史中若无该文件的成功 Read 记录，禁止输出 ADR 报告。

### 速查骨架

**问题明细表**（≤5 列）：`#` `模型`(C/G/O + 确认模型) `问题（级别）` `维度` `处理`

**模型贡献明细表**（≤6 列）：`模型` `发现` `🔴/🟡/🔵/⚪` `确认/驳回` `独有`

### 禁用写法

| 禁用 | 改为 |
|------|------|
| "多模型共发现 N 个问题" | 列出每个模型各发现几个 |
| "经交叉验证确认🔴×2" | 列出每个🔴的问题+根因+发现模型 |
| 省略某模型 | 必须在贡献明细表中列出，发现数=0 |
| 只输出 JSON | JSON 写文件，人类可读表格输出到对话 |

---

## 12. CR 来源的重新开启（精简重审模式）

### 触发

当 CR 的上溯影响分析检测到 design_gap，且用户确认重开 ADR 时，使用精简重审模式。详见 `.claude/rules/spec-evolution.md`。

### 精简 vs 完整

| 维度 | 完整 ADR | 精简重审 |
|------|---------|---------|
| 审阅范围 | 全文 | 仅受影响段落 |
| 模型数 | 3 模型 | 原发现模型 + Claude（≥2） |
| 维度覆盖 | 全部 6 维度 | 仅相关维度 |
| 产物 | 完整 Registry | 追加到现有 Registry |
| 闭环 | 全部 🔴 | 仅新增 🔴 |

### 新增 Finding 的 upstreamSource

所有由 CR 触发的 ADR Finding 必须填写 `upstreamSource` 字段（Schema 见 `docs/adr/schemas.md`）。

---

## 13. 指标体系

> 详见 `docs/adr/metrics-spec.md`。

核心指标组：审阅质量（各级别 Finding 数）、多模型价值（共识率/独有有效率）、闭环效率（🔴修复率/验收通过率）、模型可靠性（降级记录）。

---

## 14. 行为准则

1. 所有 Tier 2+ 设计文档默认三模型 ADR；仅豁免场景可跳过
2. 不自动修复——设计修改由设计者执行
3. 不把历史技术债作为默认阻断项
4. 不因单模型发现就丢弃
5. 🔴缺陷不强制循环——一次性验收后由设计者决定
6. 设计权衡争议——不简单多数投票，设计者最终判断
7. 模型结论不替代设计者最终判断
8. 三模型不得同上下文开放式聊天评审
9. 无设计文档不得编造 ADR 结果
10. 新 ADR session 必须先检索历史 Registry
11. 模型超时/不可用时自动降级
12. 每阶段结束自动写入产物文件
13. 不允许只输出合并结论而隐藏模型来源
14. 每个 Finding 必须能追溯到发现模型
15. 每个验收结论必须能追溯到验收模型
16. 反对/不确定意见必须保留
17. Claude 裁决须说明采纳和不采纳原因
18. 每轮 ADR 必须输出问题明细表 + 模型贡献明细表
19. "模型未发现新问题"不是省略贡献明细表的理由
20. JSON 产物写入文件，人类可读表格输出到对话
