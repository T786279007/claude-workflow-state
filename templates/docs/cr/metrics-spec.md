# CR 指标规格

> 本文档是 `adversarial-cr.md` 的附录，包含 CR 指标体系完整定义。
> Claude 主控在合入前写入 metrics.jsonl 时，参考本文件确保字段完整。

---

## 12.1 CR 质量指标

| 指标 | 含义 | 计算方式 |
|------|------|---------|
| `findingsTotal` | 模型提出的原始问题总数 | 所有 Reviewer 输出 finding 数之和（去重前） |
| `registrySize` | 去重后 Registry 中的 Finding 数 | Registry 长度 |
| `validFindings` | 人工确认有效的问题数 | 人工标注 true_positive 的数量 |
| `falsePositives` | 误报数 | 人工标注 false_positive 的数量 |
| `precision` | 精确率 | validFindings / registrySize |
| `p0Count` / `p1Count` / `p2Count` | 各级别数量 | Registry 中按 severity 统计 |

## 12.2 多模型价值指标

| 指标 | 含义 |
|------|------|
| `consensusFindings` | 多模型共识（≥2 模型发现）的问题数 |
| `uniqueFindings` | 单模型独有的问题数 |
| `uniqueValidFindings` | 单模型独有且人工确认有效数 |
| `uniqueValidRate` | 单模型独有有效率 = uniqueValidFindings / uniqueFindings |

## 12.3 流程效率指标

| 指标 | 含义 |
|------|------|
| `phase1DurationMin` | 阶段一审阅耗时（分钟） |
| `phase2DurationMin` | 阶段二修复耗时（分钟，含 ContinueBrief） |
| `phase3DurationMin` | 阶段三验收耗时（分钟） |
| `fixFirstPassRate` | Codex 一次修复通过率 |
| `reworkCount` | ReworkBrief 打回次数 |
| `continueBriefTriggered` | ContinueBrief 触发次数 |
| `continueBriefRecovered` | ContinueBrief 恢复成功次数 |

## 12.4 模型可靠性指标

| 指标 | 含义 |
|------|------|
| `reviewerTimeoutModels` | Reviewer 阶段超时的模型列表 |
| `reviewerCompletedModels` | Reviewer 阶段成功完成的模型数 |
| `reviewerTimeoutRate` | Reviewer 超时率 = 超时次数 / 总 Reviewer 调用次数 |
| `degradation` | 降级详情对象（见下），含 reviewerDegraded / fixerDegraded / verifierDegraded / claudeCompensated / severity |

### degradation 对象结构

```json
{
  "degradation": {
    "reviewerDegraded": ["Codex"],
    "reviewerCompleted": ["Gemini", "OpenCode"],
    "reviewerRunning": [],
    "fixerDegraded": false,
    "verifierDegraded": false,
    "claudeCompensated": ["实现正确性"],
    "livenessChecks": 2,
    "severity": "minor"
  }
}
```

## 12.5 分流指标

| 指标 | 含义 |
|------|------|
| `manualTrigger` | 是否人工关键词触发（true/false） |
| `introducedByCurrentDiff` | 本次 diff 引入的问题数（vs historical_debt） |
| `dGroupEntered` | 是否进入阶段二+三 |
| `dGroupCompleted` | 阶段二+三是否完成闭环 |

## 12.6 模型观点溯源指标

| 指标 | 含义 |
|------|------|
| `findingsWithFullTrace` | modelOpinions 完整填写的 Finding 数（目标 = registrySize） |
| `crossValidationFullParticipation` | 所有可用模型参与交叉验证的 Finding 数 |
| `modelTimeoutInCrossValidation` | 交叉验证中模型超时/未参与的 Finding 数 |
| `disputedFindings` | 存在模型反对（REJECT）的 Finding 数 |
| `claudeOverruleCount` | Claude 裁决与多数模型意见不一致的次数 |
| `dissentingOpinionsPreserved` | 反对意见被保留在 modelOpinions 中的次数 |

## 12.7 修复验收溯源指标

| 指标 | 含义 |
|------|------|
| `verdictsWithModelBreakdown` | modelVerdicts 完整填写的 Verdict 数（目标 = FixTask 数） |
| `verificationModelCount` | 参与验收的模型数（original_finder + fresh_eyes） |
| `newIssuesFoundInVerification` | 验收阶段发现的新 P0/P1 数 |
| `verdictDissentingCount` | 验收中模型意见不一致（部分 PASS 部分 FAIL）的次数 |

## 记录方式

指标以 JSON 行追加到 `docs/cr/metrics.jsonl`，每次 CR 一行：

```json
{"date":"2026-06-03","module":"coefficient-allocation","manualTrigger":false,"findingsTotal":16,"registrySize":12,"validFindings":10,"falsePositives":0,"precision":0.83,"p0Count":1,"p1Count":4,"p2Count":5,"consensusFindings":3,"uniqueFindings":9,"uniqueValidFindings":7,"uniqueValidRate":0.78,"findingsWithFullTrace":12,"crossValidationFullParticipation":11,"disputedFindings":2,"claudeOverruleCount":1,"dissentingOpinionsPreserved":2,"phase1DurationMin":12,"fixFirstPassRate":1.0,"reworkCount":0,"continueBriefTriggered":0,"verdictsWithModelBreakdown":1,"newIssuesFoundInVerification":0,"verdictDissentingCount":0,"reviewerTimeoutModels":[],"reviewerCompletedModels":3,"dGroupEntered":true,"dGroupCompleted":true,"introducedByCurrentDiff":8}
```
