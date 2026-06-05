# ARR 指标规格

> 本文档是 `adversarial-rr.md` 的附录，包含 ARR 指标体系完整定义。
> Claude 主控在合入前写入 metrics.jsonl 时，参考本文件确保字段完整。

---

## 审阅质量指标

| 指标 | 含义 | 计算方式 |
|------|------|---------|
| `findingsTotal` | 模型提出的原始问题总数 | 所有 Reviewer 输出 finding 数之和（去重前） |
| `registrySize` | 去重后 Registry 中的 Finding 数 | Registry 长度 |
| `defectCount` | 🔴需求缺陷数 | Registry 中 severity=requirement_defect 的数量 |
| `riskCount` | 🟡需求风险数 | severity=requirement_risk 的数量 |
| `suggestionCount` | 🔵需求建议数 | severity=requirement_suggestion 的数量 |
| `omissionCount` | ⚪遗漏项数 | severity=omission 的数量 |

## 多模型价值指标

| 指标 | 含义 |
|------|------|
| `consensusFindings` | 多模型共识（≥2 模型发现）的问题数 |
| `uniqueFindings` | 单模型独有的问题数 |
| `uniqueValidFindings` | 单模型独有且交叉验证确认有效数 |
| `uniqueValidRate` | 单模型独有有效率 = uniqueValidFindings / uniqueFindings |

## 闭环效率指标

| 指标 | 含义 |
|------|------|
| `phase1DurationMin` | 阶段一审阅耗时（分钟） |
| `phase3DurationMin` | 阶段三验收耗时（分钟） |
| `defectFixRate` | 🔴修复率 = fixedCount / defectCount |
| `verdictPassRate` | 验收 PASS 率 = passCount / totalVerdicts |

## 模型可靠性指标

| 指标 | 含义 |
|------|------|
| `reviewerCompletedModels` | Reviewer 阶段成功完成的模型数 |
| `degradation` | 降级详情对象（含 reviewerDegraded / claudeCompensated） |

### degradation 对象结构

```json
{
  "degradation": {
    "reviewerDegraded": ["Gemini"],
    "reviewerCompleted": ["OpenCode"],
    "claudeCompensated": ["需求完整性", "范围与依赖"],
    "severity": "minor"
  }
}
```

## 记录方式

指标以 JSON 行追加到 `docs/arr/metrics.jsonl`，每次 ARR 一行：

```json
{"date":"2026-06-04","module":"personnel-update","findingsTotal":6,"registrySize":5,"defectCount":1,"riskCount":2,"suggestionCount":1,"omissionCount":1,"consensusFindings":2,"uniqueFindings":3,"uniqueValidFindings":2,"uniqueValidRate":0.67,"phase1DurationMin":6,"defectFixRate":1.0,"verdictPassRate":1.0,"reviewerCompletedModels":3,"degradation":{"reviewerDegraded":[],"reviewerCompleted":["Gemini","OpenCode"],"claudeCompensated":[]}}
```
