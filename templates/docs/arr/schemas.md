# ARR JSON Schema 参考

> 本文档是 `adversarial-rr.md` 的附录，包含所有 JSON Schema 定义。
> ARR 执行时按需读取；日常对话不加载。

---

## Reviewer Finding Schema（对应 Reviewer 输出版）

各模型独立审阅时输出，字段精简以保证模型合规率。

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["canonicalFindingId", "severity", "dimension", "title", "description", "evidence", "discoveredBy", "confidence"],
  "properties": {
    "canonicalFindingId": { "type": "string", "pattern": "^R-[A-Z]{2}-\\d{3}$" },
    "severity": { "enum": ["requirement_defect", "requirement_risk", "requirement_suggestion", "omission"] },
    "dimension": { "enum": ["clarity", "completeness", "business_rationale", "tech_feasibility", "scope_dependency"] },
    "title": { "type": "string", "minLength": 5 },
    "description": { "type": "string" },
    "evidence": { "type": "string", "minLength": 10, "description": "需求文档中的具体段落/章节引用" },
    "discoveredBy": { "type": "array", "items": { "enum": ["Claude", "Gemini", "OpenCode"] }, "minItems": 1 },
    "confidence": { "enum": ["confirmed", "debated", "single"] },
    "suggestion": { "type": "string", "description": "建议的改进方向（可选但推荐）" }
  }
}
```

## Registry Complete Schema（Registry 完整版）

Claude 汇总后写入 `docs/arr/findings/`，增加模型溯源字段。

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["canonicalFindingId", "severity", "dimension", "title", "description", "evidence", "discoveredBy", "confidence", "status", "modelOpinions", "evidenceSummary"],
  "properties": {
    "canonicalFindingId": { "type": "string", "pattern": "^R-[A-Z]{2}-\\d{3}$" },
    "severity": { "enum": ["requirement_defect", "requirement_risk", "requirement_suggestion", "omission"], "description": "初始严重级（Reviewer 原始判定）" },
    "finalSeverity": { "enum": ["requirement_defect", "requirement_risk", "requirement_suggestion", "omission"], "description": "交叉验证后的最终严重级，仅在被调整时填写" },
    "dimension": { "enum": ["clarity", "completeness", "business_rationale", "tech_feasibility", "scope_dependency"] },
    "title": { "type": "string", "minLength": 5 },
    "description": { "type": "string" },
    "evidence": { "type": "string", "minLength": 10, "description": "原始发现模型的证据原文" },
    "evidenceSummary": { "type": "string", "minLength": 5, "description": "Claude 汇总后的一句话证据摘要" },
    "discoveredBy": { "type": "array", "items": { "enum": ["Claude", "Gemini", "OpenCode"] }, "minItems": 1 },
    "sourceFindingIds": { "type": "array", "items": { "type": "string" }, "description": "各模型原始输出的 finding ID" },
    "confidence": { "enum": ["confirmed", "debated", "single"] },
    "suggestion": { "type": "string", "description": "原始 Reviewer 的建议（如有）" },
    "status": { "enum": ["confirmed", "rejected", "needs_more_context", "requirement_tradeoff", "historical_debt"], "description": "Claude 汇总后的状态判定" },
    "statusReason": { "type": "string", "minLength": 10, "description": "Claude 对该状态判定的理由" },
    "fixAction": { "type": "string", "description": "仅 requirement_defect + confirmed 时填写，建议的修改方向" },
    "requirementOwnerResponse": { "type": "string", "description": "需求方的采纳/不采纳决定及理由（阶段二填写）" },
    "upstreamSource": {
      "type": "object",
      "description": "若此 Finding 由下游 CR Finding 触发，记录来源信息",
      "properties": {
        "crFindingId": { "type": "string", "pattern": "^F-[A-Z]{2}-\\d{3}$" },
        "promotedFrom": { "enum": ["new_discovery", "historical_debt", "spec_drift"] },
        "promotedAt": { "type": "string", "format": "date-time" },
        "originalSeverity": { "enum": ["P0", "P1", "P2"], "description": "在原 CR 中的严重级" }
      }
    },
    "modelOpinions": {
      "type": "array",
      "minItems": 1,
      "description": "每个参与模型对该 Finding 的观点。由 Claude 在交叉验证阶段汇总填入。",
      "items": {
        "type": "object",
        "required": ["model", "role", "stance", "summary"],
        "properties": {
          "model": { "enum": ["Claude", "Gemini", "OpenCode"] },
          "role": { "enum": ["discoverer", "validator", "dissenter"] },
          "stance": { "enum": ["FOUND", "CONFIRM", "REJECT", "UNCERTAIN", "SEVERITY_ADJUST"] },
          "severityOpinion": { "enum": ["requirement_defect", "requirement_risk", "requirement_suggestion", "omission", "not_applicable"] },
          "summary": { "type": "string", "minLength": 5 },
          "evidence": { "type": "string" },
          "confidence": { "enum": ["high", "medium", "low"] }
        }
      }
    }
  }
}
```

> **分阶段填写规则**：Reviewer 只填精简版（8 个 required 字段）。Claude 汇总时补充 `modelOpinions`、`evidenceSummary`、`statusReason`、`fixAction`。`requirementOwnerResponse` 在需求方完成阶段二后补充。

---

## Verdict Schema

仅🔴缺陷生成 Verdict。

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["findingId", "verifiedAt", "verifiedBy", "resolution"],
  "properties": {
    "findingId": { "type": "string", "pattern": "^R-[A-Z]{2}-\\d{3}$" },
    "verifiedAt": { "type": "string", "format": "date-time" },
    "verifiedBy": { "type": "array", "items": { "type": "object", "required": ["model", "role"], "properties": {
      "model": { "enum": ["Claude", "Gemini", "OpenCode"] },
      "role": { "enum": ["original_finder", "aggregator"] }
    }}, "minItems": 1 },
    "resolution": { "enum": ["PASS", "FAIL", "PARTIAL"] },
    "evidence": { "type": "string", "minLength": 5, "description": "需求文档中体现修复的位置和内容" },
    "modelVerdicts": {
      "type": "array", "minItems": 1,
      "description": "每个验收模型的独立 verdict",
      "items": {
        "type": "object",
        "required": ["model", "role", "resolution", "evidence"],
        "properties": {
          "model": { "enum": ["Claude", "Gemini", "OpenCode"] },
          "role": { "enum": ["original_finder", "aggregator"] },
          "resolution": { "enum": ["PASS", "FAIL", "PARTIAL"] },
          "evidence": { "type": "string", "minLength": 5 }
        }
      }
    },
    "requirementOwnerIntent": { "type": "string", "description": "如需求方明确不采纳，记录理由" }
  }
}
```

## 判定规则速查

| 判定 | 条件 |
|------|------|
| **PASS** | 🔴缺陷在需求文档中已修正，修正方案合理 |
| **FAIL** | 🔴缺陷未修正或修正方案有新的硬伤 |
| **PARTIAL** | 部分修正，剩余问题可降级为🟡或🔵 |

## 严重级定义（需求专属）

| 级别 | 含义 | 典型场景 | 处理 |
|------|------|---------|------|
| 🔴 **requirement_defect** | 需求有硬伤，按此需求开发会导致返工或不可用 | 需求逻辑矛盾、验收标准不可衡量、关键场景遗漏、与现有系统根本冲突 | 必须修改+验收 |
| 🟡 **requirement_risk** | 需求存在风险点，建议澄清或调整 | 优先级不明确、依赖未就绪、描述模糊、时间线偏乐观 | 需求方自行判断 |
| 🔵 **requirement_suggestion** | 有更好的需求表达或增强方向 | UX 优化建议、文案改进、交互流程优化 | 需求方自行判断 |
| ⚪ **omission** | 需求文档遗漏应覆盖的内容 | 未考虑某角色、未描述异常流程、缺少非功能性需求 | 需求方补充 |

## 维度定义

| 维度 key | 中文 | 关注点 |
|---------|------|--------|
| `clarity` | 需求清晰度 | 描述是否清晰无歧义、验收标准是否明确可衡量、是否有二义性 |
| `completeness` | 需求完整性 | 用户场景覆盖（正常/边界/异常）、角色完整性、非功能性需求 |
| `business_rationale` | 业务合理性 | 与业务目标一致性、逻辑自洽、优先级合理、是否过度需求 |
| `tech_feasibility` | 技术可行性（需求阶段） | 现有技术栈可实现性、技术阻碍、是否需要不合理架构变更 |
| `scope_dependency` | 范围与依赖 | 范围界定、外部依赖（系统/团队/数据）识别、范围蔓延风险 |
