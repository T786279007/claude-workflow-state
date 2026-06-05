# RR-Generate：多模型对抗式 PRD 生成协议

> 状态：草稿 | 关联：`adversarial-rr.md` `docs/plans/2026-06-05-pipeline-orchestration-layer.md`
> 对应阶段：Stage 0（RR_GENERATE）

---

## TL;DR

用户输入一句话需求 → Claude 澄清+分解 → Gemini + OpenCode 并行生成 PRD 草稿 → Claude 对抗式合成完整 PRD → 自动进入 ARR 审阅。

本阶段解决的问题：**不需要用户手动写完整 PRD，从模糊需求自动生成结构化的高质量 PRD。**

---

## 1. 流程

```
用户输入简单需求（一句话 / 一段话）
  ↓
Phase A: 澄清与分解（Claude 主控）
  ├─ 检测需求模糊度，必要时追问 2-3 个澄清问题
  ├─ 将用户需求分解为结构化需求要点
  └─ 输出需求要点清单
  ↓
Phase B: 多模型并行生成
  ├─ Gemini   → 独立生成 PRD 草稿（侧重：场景完整性、边界路径）
  ├─ OpenCode → 独立生成 PRD 草稿（侧重：技术可行性、依赖关系）
  └─ Claude   → 独立生成 PRD 草稿（侧重：业务合理性、验收标准）
  ↓
Phase C: 对抗式合成（Claude 主控）
  ├─ 三份草稿逐段落对比
  ├─ 共识点 → 保留
  ├─ 独有洞察 → 评估后采纳/舍弃
  ├─ 矛盾点 → Claude 仲裁（注明原因）
  ├─ 共漏点 → Claude 补充
  └─ 输出：完整结构化 PRD
  ↓
Phase D: 质量门禁
  ├─ PRD Schema 校验
  ├─ 完整性检查（正常/边界/异常场景是否覆盖）
  └─ 通过 → 写入 docs/prd/{module}.md → 自动触发 ARR
```

---

## 2. Phase A：澄清与分解

### 2.1 澄清触发条件

Claude 检测以下任一信号时，先追问再分解：

| 信号 | 示例 |
|------|------|
| 角色不明确 | "做一个审批系统" — 谁审批？审批什么？ |
| 范围模糊 | "优化性能" — 哪些页面？什么指标？ |
| 无验收标准 | "加一个导出功能" — 导出什么格式？什么数据？ |
| 多个可能方案 | "实时通知" — WebSocket 还是轮询？ |

**约束**：最多追问 3 轮，每轮 2-3 个问题。如果 3 轮后仍模糊，Claude 做合理假设并标注 `⚠️ 假设`。

### 2.2 分解输出格式

```json
{
  "module": "模块名",
  "summary": "一句话需求概述",
  "requirementPoints": {
    "functional": [
      { "id": "F-01", "description": "...", "priority": "P0|P1|P2" }
    ],
    "nonFunctional": [
      { "id": "NF-01", "description": "...", "dimension": "性能|安全|可用性|可维护性" }
    ],
    "userRoles": [
      { "id": "R-01", "name": "角色名", "scenarios": ["场景1", "场景2"] }
    ],
    "constraints": [
      { "id": "C-01", "description": "...", "type": "技术|业务|时间|依赖" }
    ],
    "acceptanceCriteria": [
      { "id": "AC-01", "description": "...", "measurable": true }
    ]
  },
  "assumptions": [
    { "id": "A-01", "description": "Claude 做的假设", "reason": "为什么做这个假设" }
  ],
  "openQuestions": [
    { "id": "Q-01", "question": "待用户澄清的问题" }
  ]
}
```

---

## 3. Phase B：多模型并行生成

### 3.1 生成模型与视角

| 模型 | 侧重（非限制） | 标签 |
|------|-------------|------|
| Gemini | 场景完整性、边界路径、异常流程、用户故事 | `completeness` |
| OpenCode | 技术可行性、依赖关系、数据流、接口契约 | `feasibility` |
| Claude | 业务合理性、验收标准、优先级、范围界定 | `business` |

每个模型必须覆盖 PRD 全部章节（见 §3.2），只是侧重点不同。

### 3.2 PRD 标准章节

每个模型生成的 PRD 草稿必须包含：

```
1. 概述（背景、目标、范围）
2. 用户角色与场景（正常流程 + 边界场景 + 异常场景）
3. 功能需求（按优先级排列，含依赖关系）
4. 非功能性需求（性能、安全、可用性、可维护性）
5. 验收标准（可衡量、可测试）
6. 约束与依赖（技术约束、业务约束、外部依赖）
7. 风险与假设（已知风险、未澄清的假设）
8. 优先级与分期（P0 必做 / P1 应做 / P2 可做）
```

### 3.3 Reviewer Schema（输出校验）

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["module", "overview", "userRoles", "functionalRequirements", "nonFunctionalRequirements", "acceptanceCriteria", "constraints", "risks", "priority"],
  "properties": {
    "module": { "type": "string" },
    "overview": { "type": "object", "required": ["background", "goal", "scope"] },
    "userRoles": { "type": "array", "minItems": 1, "items": { "type": "object", "required": ["name", "scenarios"] } },
    "functionalRequirements": { "type": "array", "minItems": 1, "items": { "type": "object", "required": ["id", "description", "priority", "scenario"] } },
    "nonFunctionalRequirements": { "type": "array", "items": { "type": "object", "required": ["id", "description", "dimension"] } },
    "acceptanceCriteria": { "type": "array", "minItems": 1, "items": { "type": "object", "required": ["id", "description"] } },
    "constraints": { "type": "array", "items": { "type": "object", "required": ["id", "description"] } },
    "risks": { "type": "array", "items": { "type": "object", "required": ["id", "description"] } },
    "priority": { "type": "object", "required": ["p0", "p1", "p2"] }
  }
}
```

---

## 4. Phase C：对抗式合成

### 4.1 合成策略

Claude 读取 Gemini、OpenCode 的 PRD 草稿 + 自己的草稿，逐章节合成：

| 情况 | 处理 | 标注 |
|------|------|------|
| **三份一致** | 保留，选表述最清晰的版本 | `[共识]` |
| **两份一致 + 一份不同** | 保留共识，评估差异：合理→采纳，不合理→舍弃 | `[2:1 采纳]` / `[2:1 舍弃]` |
| **三份各不相同** | Claude 仲裁，选最佳方案，注明取舍理由 | `[仲裁]` |
| **三份都没覆盖** | Claude 补写 | `[补充]` |
| **一份独特但优秀** | 采纳并标注来源模型 | `[{model} 独有]` |

### 4.2 合成输出格式

在最终 PRD 中，每个需求的来源可追溯：

```markdown
## 3. 功能需求

### F-01：用户可导入员工名单
- **描述**：... [Claude+Gemini共识]
- **场景**：正常导入、重复导入、超量导入 [Gemini 独有-边界补充]
- **验收**：导入成功率 > 99%，重复自动去重 [OpenCode 独有-量化标准]
```

### 4.3 合成门禁

合成完成后 Claude 自检：

- [ ] 所有 8 个标准章节已覆盖
- [ ] 正常/边界/异常场景至少各 1 个
- [ ] 每个功能需求有可衡量的验收标准
- [ ] 假设（Phase A 标注的）在 PRD 中明确标注 `⚠️ 假设`
- [ ] PRD 通过 Schema 校验
- [ ] 生成来源可追溯（标注了模型来源）

---

## 5. Phase D：质量门禁

### 5.1 自动检查

| 检查项 | 通过标准 | 失败处理 |
|--------|---------|---------|
| Schema 校验 | 所有 required 字段已填 | 补写缺失字段 |
| 场景覆盖 | 正常/边界/异常各 ≥ 1 | 补写缺失场景 |
| 可衡量性 | 每个 AC 有量化指标 | 量化或标注"不可量化原因" |
| 长度 | 1000-8000 字 | 过长则精简，过短则展开 |

### 5.2 人工快速确认（可选）

如果 Phase A 中有 `openQuestions` 未澄清，在进入 ARR 前展示给用户确认。无遗留问题则直接进入 ARR。

---

## 6. 与 ARR 衔接

PRD 写入 `docs/prd/{module}.md` 后，编排层自动检测到文件存在 + 无 ARR Registry → 触发 STAGE_1_ARR_REVIEW。

ARR Reviewer 看到的是完整的、结构化的 PRD，与手动编写的 PRD 完全相同——ARR 规则无需任何修改。

### 6.1 ARR 对生成式 PRD 的特别关注

ARR Reviewer Prompt 中追加一段（Claude 在准备 Reviewer Prompt 时自动注入）：

```
⚠️ 本 PRD 由多模型对抗式生成（RR-Generate）。
请特别关注：
1. 生成时标注的"⚠️ 假设"是否合理
2. 不同模型来源的段落之间是否有逻辑矛盾
3. 补充段落是否与共识段落一致
```

---

## 7. 模型可用性降级

| 场景 | 处理 |
|------|------|
| Gemini 不可用 | Claude + OpenCode 双模型生成 → 合成 |
| OpenCode 不可用 | Claude + Gemini 双模型生成 → 合成 |
| 两者都不可用 | Claude 独立生成 PRD，标注"单模型生成" |
| 全部不可用 | 标记 `failed`，等待人工 |

降级记录写入 `state.json` 的 `degradationLog`。

---

## 8. 指标

| 指标 | 说明 |
|------|------|
| 澄清轮数 | Phase A 追问次数 |
| 生成耗时 | Phase B 并行生成耗时（取最慢模型） |
| 合成采纳率 | Phase C 各模型被采纳的独有贡献占比 |
| 独立发现率 | 仅单模型发现的合理需求占总需求比例 |
| 补写率 | Phase C Claude 补充的内容占比 |
| 首次 ARR 通过率 | 生成 PRD 第一次 ARR 即无 open 🔴 的概率 |
