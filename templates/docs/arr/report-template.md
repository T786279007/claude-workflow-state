# ARR 最终报告模板

> 本文档是 `adversarial-rr.md` 的附录，包含 ARR 最终报告的模型观点汇总模板。
> Claude 主控在合入前必须 Read 本文件，按模板写入 `docs/arr/reports/YYYY-MM-DD-{module}-report.md`。

---

## 各模型发现问题统计

| 模型 | 发现数 | 🔴 | 🟡 | 🔵 | ⚪ | 被确认数 | 被驳回数 | 独有有效问题 |
|---:|---:|---:|---:|---:|:---:|:---:|---:|
| Claude | | | | | | | | |
| Gemini | | | | | | | | |
| OpenCode | | | | | | | | |

## 关键 Finding 的模型分歧

| Finding | 支持模型 | 反对模型 | 不确定模型 | 最终裁决 | 裁决理由 |
|---|---|---|---|---|---|

## 🔴缺陷修复验收

| Finding | 发现模型 | 修复方式 | Verdict | 备注 |
|---|---|---|---|---|

## Claude 汇总裁决说明

- 哪些模型观点被采纳：
- 哪些模型观点未采纳：
- 未采纳原因：
- 是否存在未解决的需求权衡：

---

## 产物门禁

最终报告写入前检查：
- [ ] 模型统计表已填写（各模型数据完整）
- [ ] 分歧表已填写（每个争议 Finding 有记录）
- [ ] 🔴修复验收表已填写（每个🔴有记录）
- [ ] 裁决说明已填写

---

## Workflow 短记录格式

`0_AGENT_WORKFLOW.md` 的 ARR 短记录：

```markdown
### YYYY-MM-DD HH:mm - ARR 完成：{模块名}

- 产物：docs/arr/findings/YYYY-MM-DD-{module}-registry.json
- 模型：Claude/Gemini/OpenCode 三模型独立审阅
- Finding：🔴×N 🟡×N 🔵×N ⚪×N
- 共识率：(consensusFindings/registrySize)%
- 🔴修复：N/N PASS
- 残余：{未关闭问题说明}
```
