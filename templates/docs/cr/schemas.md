# CR JSON Schema 参考

> 本文档是 `adversarial-cr.md` 的附录，包含所有 JSON Schema 定义。
> CR 执行时按需读取；日常对话不加载。

---

## Reviewer Finding Schema（对应 Reviewer 输出版）

各模型独立审阅时输出，字段精简以保证模型合规率。

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["canonicalFindingId", "severity", "title", "description", "locations", "evidence", "discoveredBy", "confidence"],
  "properties": {
    "canonicalFindingId": { "type": "string", "pattern": "^F-[A-Z]{2}-\\d{3}$" },
    "severity": { "enum": ["P0", "P1", "P2"] },
    "title": { "type": "string", "minLength": 5 },
    "description": { "type": "string" },
    "locations": { "type": "array", "items": { "type": "string" }, "minItems": 1 },
    "evidence": { "type": "string", "minLength": 10 },
    "discoveredBy": { "type": "array", "items": { "enum": ["Claude", "Codex", "Gemini", "OpenCode"] }, "minItems": 1 },
    "confidence": { "enum": ["confirmed", "debated", "single"] }
  }
}
```

## Registry Complete Schema（Registry 完整版）

Claude 汇总后写入 `docs/cr/findings/`，增加模型溯源字段。

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["canonicalFindingId", "severity", "title", "description", "locations", "evidence", "discoveredBy", "confidence", "status", "modelOpinions", "humanRequired", "evidenceSummary"],
  "properties": {
    "canonicalFindingId": { "type": "string", "pattern": "^F-[A-Z]{2}-\\d{3}$" },
    "severity": { "enum": ["P0", "P1", "P2"], "description": "初始严重级（Reviewer 原始判定）" },
    "finalSeverity": { "enum": ["P0", "P1", "P2"], "description": "交叉验证后的最终严重级，仅在被调整时填写" },
    "title": { "type": "string", "minLength": 5 },
    "description": { "type": "string" },
    "locations": { "type": "array", "items": { "type": "string" }, "minItems": 1 },
    "evidence": { "type": "string", "minLength": 10, "description": "原始发现模型的证据原文" },
    "evidenceSummary": { "type": "string", "minLength": 5, "description": "Claude 汇总后的一句话证据摘要" },
    "discoveredBy": { "type": "array", "items": { "enum": ["Claude", "Codex", "Gemini", "OpenCode"] }, "minItems": 1 },
    "sourceFindingIds": { "type": "array", "items": { "type": "string" }, "description": "各模型原始输出的 finding ID，用于追溯到 Reviewer 原始报告" },
    "confidence": { "enum": ["confirmed", "debated", "single"] },
    "status": { "enum": ["pending_validation", "confirmed", "rejected", "needs_more_context", "needs_function_input", "historical_debt", "promoted_for_upstream_fix", "resolved_by_upstream"], "description": "Claude 汇总后的状态判定" },
    "statusReason": { "type": "string", "minLength": 10, "description": "Claude 对该状态判定的理由" },
    "introducedByCurrentDiff": { "type": "boolean" },
    "enterFixLoop": { "type": "boolean" },
    "humanRequired": { "type": "boolean", "description": "是否需要人工确认" },
    "humanInputType": { "enum": ["business_decision", "scope_clarification", "defer_or_include"], "description": "仅 humanRequired=true 时填写" },
    "upstreamImpact": {
      "type": "object",
      "description": "仅当 CR Finding 揭示 PRD/设计缺口时填写。由 Claude 在上溯影响分析阶段填入。",
      "required": ["detected", "level"],
      "properties": {
        "detected": { "type": "boolean" },
        "level": { "enum": ["none", "prd_gap", "design_gap", "both"] },
        "prdFindings": {
          "type": "array",
          "items": { "type": "string", "pattern": "^R-[A-Z]{2}-\\d{3}$" },
          "description": "由此 CR Finding 触发的 ARR Finding ID 列表"
        },
        "designFindings": {
          "type": "array",
          "items": { "type": "string", "pattern": "^D-[A-Z]{2}-\\d{3}$" },
          "description": "由此 CR Finding 触发的 ADR Finding ID 列表"
        },
        "rationale": { "type": "string", "description": "为什么此 Finding 揭示上游缺口" },
        "severity": { "enum": ["P0", "P1", "P2"], "description": "上游修复的紧迫程度" }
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
          "model": { "enum": ["Claude", "Codex", "Gemini", "OpenCode"] },
          "role": { "enum": ["discoverer", "validator", "dissenter", "verifier", "fresh_eyes", "aggregator"] },
          "stance": { "enum": ["FOUND", "CONFIRM", "REJECT", "UNCERTAIN", "SEVERITY_ADJUST"] },
          "severityOpinion": { "enum": ["P0", "P1", "P2", "not_applicable"] },
          "summary": { "type": "string", "minLength": 5 },
          "evidence": { "type": "string" },
          "locations": { "type": "array", "items": { "type": "string" } },
          "confidence": { "enum": ["high", "medium", "low"] }
        }
      }
    }
  }
}
```

> **分阶段填写规则**：Reviewer 各模型只填精简版（10 个 required 字段）。Claude 汇总时补充 `modelOpinions`、`evidenceSummary`、`statusReason` 等溯源字段。

## FixTask Schema

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["id", "title", "priority", "instructions", "sourceFindings", "acceptanceCriteria", "touchedFiles", "affectedModules", "maxRetries", "fixRationale"],
  "properties": {
    "id": { "type": "string", "pattern": "^FT-\\d{3}$" },
    "title": { "type": "string" },
    "priority": { "enum": ["P0", "P1", "P2"] },
    "instructions": { "type": "string" },
    "sourceFindings": { "type": "array", "items": { "type": "string", "pattern": "^F-[A-Z]{2}-\\d{3}$" }, "minItems": 1 },
    "fixRationale": { "type": "string", "minLength": 10, "description": "Claude 修复决策理由：基于哪些模型观点、为什么采纳/不采纳" },
    "modelConsensus": {
      "type": "object",
      "description": "修复决策的模型共识摘要。详细 modelOpinions 见 Finding Registry。",
      "required": ["discoveredBy", "confirmedBy"],
      "properties": {
        "discoveredBy": { "type": "array", "items": { "type": "string" } },
        "confirmedBy": { "type": "array", "items": { "type": "string" } },
        "dissentedBy": { "type": "array", "items": { "type": "string" } },
        "uncertainBy": { "type": "array", "items": { "type": "string" } }
      }
    },
    "acceptanceCriteria": {
      "type": "array",
      "items": {
        "type": "object",
        "required": ["id", "description", "verifyBy"],
        "properties": {
          "id": { "type": "string" },
          "description": { "type": "string" },
          "verifyBy": { "enum": ["test", "model_check", "manual"] }
        }
      },
      "minItems": 1
    },
    "touchedFiles": { "type": "array", "items": { "type": "string" }, "minItems": 1 },
    "affectedModules": { "type": "array", "items": { "type": "string" }, "minItems": 1 },
    "maxRetries": { "type": "integer", "minimum": 0, "maximum": 3 }
  }
}
```

> **模型来源追溯**：FixPackage 通过 `sourceFindings` 引用 Finding Registry（含完整 modelOpinions），通过 `modelConsensus` 提供修复决策的模型共识快照，通过 `fixRationale` 记录 Claude 的修复决策理由。

## Verdict Schema

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["taskId", "verifiedAt", "verifiedBy", "resolution", "criteriaResults", "modelVerdicts"],
  "properties": {
    "taskId": { "type": "string", "pattern": "^FT-\\d{3}$" },
    "verifiedAt": { "type": "string", "format": "date-time" },
    "verifiedBy": { "type": "array", "items": { "type": "object", "required": ["model", "role"], "properties": {
      "model": { "enum": ["Claude", "Codex", "Gemini", "OpenCode"] },
      "role": { "enum": ["original_finder", "fresh_eyes", "aggregator"] }
    }}, "minItems": 2 },
    "resolution": { "enum": ["PASS", "FAIL", "PARTIAL", "ABORT"] },
    "modelVerdicts": {
      "type": "array", "minItems": 1,
      "description": "每个验收模型的独立 verdict。不得只输出最终合并结论。",
      "items": {
        "type": "object",
        "required": ["model", "role", "resolution", "evidence"],
        "properties": {
          "model": { "enum": ["Claude", "Codex", "Gemini", "OpenCode"] },
          "role": { "enum": ["original_finder", "fresh_eyes", "aggregator"] },
          "resolution": { "enum": ["PASS", "FAIL", "PARTIAL", "ABORT"] },
          "evidence": { "type": "string", "minLength": 5 },
          "criteriaResults": { "type": "array", "items": { "type": "object", "required": ["criterionId", "status", "evidence"], "properties": {
            "criterionId": { "type": "string" },
            "status": { "enum": ["PASS", "FAIL"] },
            "evidence": { "type": "string" }
          }}},
          "newIssues": { "type": "array", "description": "该模型在验收中发现的新问题", "items": { "type": "object", "required": ["id", "severity", "description"], "properties": {
            "id": { "type": "string" },
            "severity": { "enum": ["P0", "P1", "P2"] },
            "description": { "type": "string" },
            "location": { "type": "string" }
          }}}
        }
      }
    },
    "criteriaResults": { "type": "array", "items": { "type": "object", "required": ["criterionId", "status", "evidence"], "properties": {
      "criterionId": { "type": "string" },
      "status": { "enum": ["PASS", "FAIL"] },
      "evidence": { "type": "string" }
    }}},
    "recommendation": { "type": "string", "description": "Claude 汇总建议：合入 / 打回 / 部分合入" }
  }
}
```

## 判定规则速查

| 判定 | 条件 |
|------|------|
| **PASS** | 核心 AC 全通过，无新 P0 |
| **FAIL** | 核心失败或引入新 P0 |
| **PARTIAL** | 核心通过，边缘可降级 |
| **ABORT** | 环境或模型不可用 |

## 严重级定义

| 级别 | 含义 | 典型场景 | 处理 |
|------|------|---------|------|
| **P0** | 阻断/立即处理 | 权限绕过、资金错误、数据损坏、安全漏洞、生产事故风险、核心链路不可用 | 人工确认→FixPackage→TDD→验收；不得降级 |
| **P1** | 高优先级 | 核心边界错误、错误处理缺失、可能产生错误数据、重要测试缺失 | 人工确认；影响核心链路时进阶段二+三 |
| **P2** | 一般/优化 | 测试增强、健壮性、协议格式、可维护性、低风险边界 | 不阻断合入、不进阶段二+三 |
