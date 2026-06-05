# CR 输出格式指南

> 本文档是 `adversarial-cr.md` 的附录，包含 CR 结果输出的强制格式模板和完整列说明。
> Claude 主控在输出 CR 结果前必须 Read 本文件（0 findings 场景除外）。

---

## 4.1 每轮 CR 的问题明细表

每一轮 CR（R1/R2/R3…）必须输出逐问题明细表。**模型来源独立成列，最多 5 列，适配终端宽度。**

```markdown
## 🔧 R{N} 发现的{问题类型}

| # | 模型 | 问题（级别） | 根因（文件:行号） | 修复 |
|---|:----:|------------|-----------------|------|
| 1 | C | [P0] 双源数据脱节 | service.ts:232 独立查询 | 复用 L195 结果 ✅ |
| 2 | X | [P1] 空值保护缺失 | adapter.ts:549 无校验 | 加断言 ✅ |
| 3 | G | [P2] 类型标注缺失 | helpers.ts:88 any 类型 | — 📋 |
| 4 | C+X | [P0] 金额公式错误 | calc.ts:120 分母可能为0 | 加保护 ✅ |
```

### 列说明

| 列 | 格式 | 说明 |
|----|------|------|
| `#` | 序号 | 从 1 开始 |
| `模型` | `{缩写}[+{缩写}]` | **发现模型**写最前。交叉验证确认的模型用 `+` 追加。C=Claude, X=Codex, G=Gemini, O=OpenCode。例：`C+X+G` 表示 Claude 发现、Codex+Gemini 确认 |
| `问题（级别）` | `[{P0\|P1\|P2}] {一句话描述}` | 方括号内为严重级 |
| `根因（文件:行号）` | `{文件}:{行号} {原因}` | 文件用相对路径，行号为关键行 |
| `修复` | `{摘要} {图标}` | ✅已修复 / ⏳待修复 / 📋仅记录 / ❌被驳回。图标跟在修复摘要后，不另起列 |

要求：
- **模型列不可省略**——即使单模型自审也必须填写
- 交叉验证后，模型列从 `C` 更新为 `C+X+G`（追加确认模型），表示该问题的模型溯源链路
- 根因必须含**文件:行号**
- 修复列的状态图标与修复摘要合并，不可拆分为额外列

---

## 4.2 每轮 CR 的模型贡献明细表

每轮结束后必须输出各模型的独立贡献统计。**最多 6 列，合并同类指标。**

```markdown
## 🏆 R{N} 各模型贡献明细

| 模型 | 发现 | P0/P1/P2 | 确认/驳回 | 独有 |
|------|:----:|:--------:|:--------:|:----:|
| Claude | 5 | 1/2/2 | 5/0 | 2 |
| Codex | 4 | 1/2/1 | 4/0 | 1 |
| Gemini | 3 | 0/2/1 | 2/1 | 1 |
| OpenCode | 2 | 0/1/1 | 2/0 | 0 |
```

### 列说明

| 列 | 格式 | 说明 |
|----|------|------|
| `P0/P1/P2` | `N/N/N` | 斜杠分隔的三级数量，不用三列分开 |
| `确认/驳回` | `N/N` | 交叉验证中被确认数/被驳回数 |
| `独有` | N | 仅该模型发现、其他模型均未发现的有效问题数 |

---

## 4.3 全流程总览表

多轮 CR 完成后必须输出跨轮次总览。**最多 5 列。**

```markdown
## 🏆 {N}轮CR总览

| 轮次 | 类型 | 发现 | 修复 | 状态 |
|------|------|:----:|:----:|:----:|
| R1 | 增量 diff | 14 | 6 | ✅ |
| R2 | 深度架构 | 10 | 2 | ✅ |
| R3 | 页面穿测 | 8 | 8 | ✅ |
| R4 | 修复验收 | 1(回归) | 1 | ✅ |
| **合计** | | **33** | **17** | ✅ |
```

---

## 4.4 模型观点表输出格式

Claude 汇总 Finding Registry 时，必须为每个 Finding 生成模型观点明细表，不得只写"多模型确认"。

```markdown
## Finding F-XX-001：{title}

### 汇总结论
- 最终严重级：
- 是否本次 diff 引入：
- 是否进入修复闭环：
- AI 裁决：
- 汇总理由：

### 模型观点明细

| 模型 | 角色 | 立场 | 严重级意见 | 证据摘要 | 置信度 |
|---|---|---|---|---|---|
| Claude | discoverer | FOUND | P0 | xxx | high |
| Codex | validator | CONFIRM | P0 | xxx | high |
| Gemini | validator | UNCERTAIN | P1 | xxx | medium |
| OpenCode | dissenter | REJECT | not_applicable | xxx | low |
```

要求：
1. 必须列出每个模型的 stance，不能只写"多模型确认"
2. 如果某个模型没有发现该问题，也要在交叉验证后记录其确认、反对或不确定意见
3. 如果某个模型超时或未参与，标记为 `not_participated` 或 `model_timeout`
4. Claude 最终裁决必须说明为什么采纳或不采纳某个模型观点

---

## 4.5 争议 Finding 记录格式

当模型间观点冲突时，必须输出争议记录，不能简单多数投票。优先看证据强度，P0/P1 若证据强，即使只有单模型发现也不能直接丢弃。

```markdown
## 争议 Finding：F-XX-001

### 原始问题
{description}

### 支持方观点
| 模型 | 观点 | 证据 |
|---|---|---|
| Claude | 同意问题成立 | xxx |
| Codex | 同意问题成立 | xxx |

### 反对方观点
| 模型 | 观点 | 证据 |
|---|---|---|
| OpenCode | 认为问题不成立 | xxx |

### 不确定观点
| 模型 | 观点 | 原因 |
|---|---|---|
| Gemini | 上下文不足 | xxx |

### Claude 最终裁决
- 裁决结果：confirmed / rejected / needs_more_context / needs_function_input
- 最终严重级：
- 裁决理由：
- 是否进入 D 组（阶段二+三）：
```

争议处理原则：
1. 不是简单多数投票
2. 优先看证据强度
3. P0/P1 若证据强，即使只有单模型发现，也不能直接丢弃
4. 反对意见必须被记录
5. Claude 最终裁决必须解释采纳理由

---

## 4.6 交叉验证 per-model Verdict 记录

交叉验证阶段，每个非原始发现模型必须对 Finding 出具独立验证意见。Claude 汇总时保留全部模型的 verdict，不得丢弃反对或不确定意见。

```json
{
  "findingId": "F-SE-001",
  "crossValidation": [
    {
      "verifier": "Codex",
      "verdict": "CONFIRM",
      "severityOpinion": "P0",
      "evidence": "L232 totalAmount 确为独立查询，非复用 L195 结果",
      "reason": "双源问题确实存在，严重级 P0 合理"
    },
    {
      "verifier": "Gemini",
      "verdict": "UNCERTAIN",
      "severityOpinion": "P1",
      "evidence": "未在上下文中找到 L195 的完整调用链",
      "reason": "证据链不完整，无法确认是否为同一数据流，建议降级 P1"
    },
    {
      "verifier": "OpenCode",
      "verdict": "REJECT",
      "severityOpinion": "not_applicable",
      "evidence": "L232 和 L195 分别服务于不同业务场景，双源是设计意图",
      "reason": "这不是 bug，是业务上故意分离的两个数据源"
    }
  ],
  "aggregatedDecision": {
    "decision": "confirmed",
    "finalSeverity": "P0",
    "reason": "Codex 确认双源脱节，Claude 核实两处查询条件不一致且无互斥注释。Gemini 的不确定因上下文不足而非质疑问题本身，OpenCode 的反对基于对业务语义的误读。2/3 模型确认或倾向于确认，采纳 P0。"
  }
}
```

输出要求：
1. 每个非原始发现模型必须给出 verdict（CONFIRM/REJECT/UNCERTAIN/SEVERITY_ADJUST）
2. 反对意见和不确定意见必须保留在 `crossValidation` 数组中
3. `aggregatedDecision.reason` 必须解释为什么采纳或不采纳各模型观点
4. 如果某个模型超时或未参与交叉验证，标记 `"verdict": "not_participated"` 或 `"verdict": "model_timeout"`

---

## 6.1 模型验收观点表

验收阶段不能只输出最终 PASS/FAIL。必须为每个验收模型输出独立观点表。

```markdown
## Task FT-001 验收结果

### 汇总结论
- 最终 Verdict：
- 是否通过：
- 是否引入新 P0/P1：
- Claude 汇总理由：

### 模型验收观点

| 模型 | 角色 | Verdict | AC 结果 | 新风险 | 证据 |
|---|---|---|---|---|---|
| Claude | original_finder | PASS | AC-1/2/3 PASS | 无 | 双源问题已修复，L232 复用 L195 结果 |
| Gemini | fresh_eyes | PASS | AC-1/2/3 PASS | 无 | 修复干净，未引入新问题 |
| OpenCode | fresh_eyes | PARTIAL | AC-1 PASS, AC-2 不确定 | 无 | AC-2 边界条件未覆盖完全，但核心路径 OK |
```
