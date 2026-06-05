# CR 最终报告模板

> 本文档是 `adversarial-cr.md` 的附录，包含 CR 最终报告的模型观点汇总模板和 Workflow 记录格式。
> Claude 主控在合入前必须 Read 本文件，按模板写入 `docs/cr/reports/YYYY-MM-DD-{module}-report.md`。

---

## 15.1 各模型发现问题统计

| 模型 | 发现数 | P0 | P1 | P2 | 被确认数 | 被驳回数 | 独有有效问题 |
|---:|---:|---:|---:|---:|---:|---:|
| Claude |  |  |  |  |  |  |  |
| Codex |  |  |  |  |  |  |  |
| Gemini |  |  |  |  |  |  |  |
| OpenCode |  |  |  |  |  |  |  |

## 15.2 关键 Finding 的模型分歧

| Finding | 支持模型 | 反对模型 | 不确定模型 | 最终裁决 | 裁决理由 |
|---|---|---|---|---|---|

## 15.3 修复验收模型观点

| Task | 原发现模型 Verdict | 新鲜模型 Verdict | 最终 Verdict | 是否打回 |
|---|---|---|---|---|

## 15.4 Claude 汇总裁决说明

- 哪些模型观点被采纳：
- 哪些模型观点未采纳：
- 未采纳原因：
- 是否存在未解决分歧：

## 15.5 产物门禁

最终报告写入前检查：
- [ ] 15.1 统计表已填写（各模型数据完整）
- [ ] 15.2 分歧表已填写（每个争议 Finding 有记录）
- [ ] 15.3 验收表已填写（每个 FixTask 有记录）
- [ ] 15.4 裁决说明已填写

---

## Workflow 短记录格式

`0_AGENT_WORKFLOW.md` 的 CR 短记录必须保留模型观点来源，不得只写结论。

### Finding 记录格式

```markdown
### YYYY-MM-DD HH:mm - Finding 汇总
- PR:
- Finding: F-XX-001
- discoveredBy:
- confirmedBy:
- rejectedBy:
- uncertainBy:
- finalDecision:
- finalSeverity:
- decisionReason:
```

### Verdict 记录格式

```markdown
### YYYY-MM-DD HH:mm - Verdict 汇总
- Task: FT-001
- originalFinderVerdict:
- freshEyesVerdict:
- dissentingVerdict:
- finalVerdict:
- finalReason:
```
