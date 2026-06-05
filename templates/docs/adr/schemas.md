# ADR JSON Schema 参考

> 本文档是 `adversarial-dr.md` 的附录，包含所有 JSON Schema 定义。
> ADR 执行时按需读取；日常对话不加载。

---

## Reviewer Finding Schema（对应 Reviewer 输出版）

各模型独立审阅时输出，字段精简以保证模型合规率。

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["canonicalFindingId", "severity", "dimension", "title", "description", "evidence", "discoveredBy", "confidence"],
  "properties": {
    "canonicalFindingId": { "type": "string", "pattern": "^D-[A-Z]{2}-\\d{3}$" },
    "severity": { "enum": ["design_defect", "design_risk", "design_suggestion", "omission"] },
    "dimension": { "enum": ["architecture", "tech_choice", "risk", "feasibility", "requirements", "compatibility"] },
    "title": { "type": "string", "minLength": 5 },
    "description": { "type": "string" },
    "evidence": { "type": "string", "minLength": 10, "description": "设计文档中的具体段落/章节引用" },
    "discoveredBy": { "type": "array", "items": { "enum": ["Claude", "Gemini", "OpenCode"] }, "minItems": 1 },
    "confidence": { "enum": ["confirmed", "debated", "single"] },
    "suggestion": { "type": "string", "description": "建议的改进方向（可选但推荐）" }
  }
}
```

## Registry Complete Schema（Registry 完整版）

Claude 汇总后写入 `docs/adr/findings/`，增加模型溯源字段。

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["canonicalFindingId", "severity", "dimension", "title", "description", "evidence", "discoveredBy", "confidence", "status", "modelOpinions", "evidenceSummary"],
  "properties": {
    "canonicalFindingId": { "type": "string", "pattern": "^D-[A-Z]{2}-\\d{3}$" },
    "severity": { "enum": ["design_defect", "design_risk", "design_suggestion", "omission"], "description": "初始严重级（Reviewer 原始判定）" },
    "finalSeverity": { "enum": ["design_defect", "design_risk", "design_suggestion", "omission"], "description": "交叉验证后的最终严重级，仅在被调整时填写" },
    "dimension": { "enum": ["architecture", "tech_choice", "risk", "feasibility", "requirements", "compatibility"] },
    "title": { "type": "string", "minLength": 5 },
    "description": { "type": "string" },
    "evidence": { "type": "string", "minLength": 10, "description": "原始发现模型的证据原文" },
    "evidenceSummary": { "type": "string", "minLength": 5, "description": "Claude 汇总后的一句话证据摘要" },
    "discoveredBy": { "type": "array", "items": { "enum": ["Claude", "Gemini", "OpenCode"] }, "minItems": 1 },
    "sourceFindingIds": { "type": "array", "items": { "type": "string" }, "description": "各模型原始输出的 finding ID" },
    "confidence": { "enum": ["confirmed", "debated", "single"] },
    "suggestion": { "type": "string", "description": "原始 Reviewer 的建议（如有）" },
    "status": { "enum": ["confirmed", "rejected", "needs_more_context", "design_tradeoff", "historical_debt"], "description": "Claude 汇总后的状态判定" },
    "statusReason": { "type": "string", "minLength": 10, "description": "Claude 对该状态判定的理由" },
    "fixAction": { "type": "string", "description": "仅 design_defect + confirmed 时填写，建议的修改方向" },
    "designerResponse": { "type": "string", "description": "设计者的采纳/不采纳决定及理由（阶段二填写）" },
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
          "severityOpinion": { "enum": ["design_defect", "design_risk", "design_suggestion", "omission", "not_applicable"] },
          "summary": { "type": "string", "minLength": 5 },
          "evidence": { "type": "string" },
          "confidence": { "enum": ["high", "medium", "low"] }
        }
      }
    }
  }
}
```

> **分阶段填写规则**：Reviewer 只填精简版（8 个 required 字段）。Claude 汇总时补充 `modelOpinions`、`evidenceSummary`、`statusReason`、`fixAction`。`designerResponse` 在设计者完成阶段二后补充。

---

## Verdict Schema

仅🔴缺陷生成 Verdict。

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["findingId", "verifiedAt", "verifiedBy", "resolution"],
  "properties": {
    "findingId": { "type": "string", "pattern": "^D-[A-Z]{2}-\\d{3}$" },
    "verifiedAt": { "type": "string", "format": "date-time" },
    "verifiedBy": { "type": "array", "items": { "type": "object", "required": ["model", "role"], "properties": {
      "model": { "enum": ["Claude", "Gemini", "OpenCode"] },
      "role": { "enum": ["original_finder", "aggregator"] }
    }}, "minItems": 1 },
    "resolution": { "enum": ["PASS", "FAIL", "PARTIAL"] },
    "evidence": { "type": "string", "minLength": 5, "description": "设计文档中体现修复的位置和内容" },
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
    "designerIntent": { "type": "string", "description": "如设计者明确不采纳，记录理由" }
  }
}
```

## 判定规则速查

| 判定 | 条件 |
|------|------|
| **PASS** | 🔴缺陷在设计文档中已修正，修正方案合理 |
| **FAIL** | 🔴缺陷未修正或修正方案有新的硬伤 |
| **PARTIAL** | 部分修正，剩余问题可降级为🟡或🔵 |

## 严重级定义

| 级别 | 含义 | 典型场景 | 处理 |
|------|------|---------|------|
| 🔴 **design_defect** | 方案有硬伤，按此实现会导致返工或事故 | 架构与现有系统冲突、遗漏关键数据一致性、技术选型不可行、安全漏洞未考虑 | 必须修改+验收 |
| 🟡 **design_risk** | 方案存在风险点，建议调整 | 耦合度偏高、性能预估缺量化、时间线偏乐观 | 设计者自行判断 |
| 🔵 **design_suggestion** | 有更优方案或优化点 | 替代技术、模块拆分、命名优化 | 设计者自行判断 |
| ⚪ **omission** | 方案遗漏应覆盖的点 | 未描述错误处理、未考虑边界用户、缺少回滚方案 | 设计者补充 |

## 维度定义

| 维度 key | 中文 | 关注点 |
|---------|------|--------|
| `architecture` | 架构合理性 | 模块划分、耦合度、扩展性、架构模式一致性 |
| `tech_choice` | 技术选型 | 技术方案优劣、现有技术栈兼容、复杂度 |
| `risk` | 风险评估 | 数据一致性、性能、安全、并发、单点故障 |
| `feasibility` | 可行性 | 可落地性、边界条件、时间估算、依赖就绪 |
| `requirements` | 需求对齐 | 需求覆盖度、过度设计、验收标准 |
| `compatibility` | 现有系统兼容 | 模块冲突、DB schema 安全、API 契约兼容 |
