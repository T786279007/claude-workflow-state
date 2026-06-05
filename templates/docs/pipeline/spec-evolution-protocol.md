# Spec 进化协议

> 本文档是 `.claude/rules/spec-evolution.md` 的补充协议，包含上溯影响分类算法、漂移检测矩阵和集成规范。
> Spec 进化执行时按需读取；日常对话不加载。

---

## 1. 上溯影响分类算法

### 1.1 prd_gap 检测规则

```
判定为 prd_gap 当 CR Finding 满足以下 ≥ 2 条：

□ Finding 描述中包含 "PRD"/"需求文档"/"验收标准"/"AC"/"用户场景"
□ Finding 根因可追溯到"某场景从未被描述"
□ Finding 修复后需要更新验收标准
□ Finding locations 涉及多个模块之间的交互（通常是 PRD 应描述但遗漏的）
□ Finding severity = P0 且根因是"需求理解偏差"

置信度：
  - 3+ 条命中 → high
  - 2 条命中 → medium
  - 1 条命中 → low（但仍标记，由用户确认）
```

### 1.2 design_gap 检测规则

```
判定为 design_gap 当 CR Finding 满足以下 ≥ 2 条：

□ Finding 描述中包含 "设计文档"/"架构"/"数据模型"/"API 设计"/"schema"
□ Finding 根因可追溯到"设计阶段未考虑此数据流"
□ Finding 涉及 API 契约实现与设计文档不一致
□ Finding locations 涉及 prisma/schema 或 API route 定义
□ Finding 修复涉及新增字段/表/端点，但设计文档未提及

置信度：
  - 同 prd_gap
```

### 1.3 严重级映射

```
CR P0 → 若为 prd_gap → requirement_defect
       若为 design_gap → design_defect

CR P1 → 若为 prd_gap → requirement_risk
       若为 design_gap → design_risk

CR P2 → 若为 prd_gap → requirement_suggestion
       若为 design_gap → design_suggestion
```

### 1.4 维度映射

```
CR 发现上下文 → ARR 五维度：
  用户场景/验收标准相关 → clarity
  场景遗漏/角色遗漏 → completeness
  业务逻辑矛盾 → business_rationale
  技术实现不可行 → tech_feasibility
  外部依赖未识别 → scope_dependency

CR 发现上下文 → ADR 六维度：
  模块划分/耦合问题 → architecture
  技术方案问题 → tech_choice
  数据/性能/安全风险 → risk
  不可落地实现 → feasibility
  需求覆盖问题 → requirements
  与现有系统冲突 → compatibility
```

---

## 2. Spec 漂移检测矩阵

### 2.1 检测维度

| 维度 | 检测方式 | 漂移信号 |
|------|---------|---------|
| 未规划模块 | 对比设计文档 §2 模块列表 vs git diff 新增目录 | 设计文档未提及的新目录/文件 |
| API 契约 | 对比设计文档 §4 API 列表 vs 实际路由定义 | 端点名称/方法/参数不一致 |
| 数据模型 | 对比设计文档 §3 实体定义 vs Prisma schema diff | 字段/关系/类型不一致 |
| 技术选型 | 对比设计文档 §1 技术栈 vs package.json diff | 新增未规划的依赖 |
| 架构模式 | 对比设计文档 §1 架构图 vs 实际目录结构 | 分层/模块边界不一致 |

### 2.2 漂移级别判定

| 级别 | 条件 | 处理 |
|------|------|------|
| `minor` | 仅 minor 差异（字段增减、命名微调） | 记录后继续，注入 CR prompt |
| `moderate` | 1-2 个 moderate 差异（新增模块、API 路径变更） | 呈现用户选择 |
| `major` | 重大结构差异（架构模式变更、核心数据模型重设计） | 强制暂停，必须先更新设计文档 |

### 2.3 漂移报告生成

```markdown
# Spec 漂移报告

模块：{module}
检测时间：{ISO 8601}
流水线 ID：{pipelineId}
漂移级别：minor | moderate | major

## 对比基线
- 设计文档：docs/plans/{module}.md（生成于 {date}）
- 代码实现：git diff {baseRef}...HEAD

## 漂移发现

### {维度}：{漂移项标题}
- 设计文档描述：{原文引用}
- 实际实现：{代码位置和内容}
- 差异分析：{一句话说明}
- 建议操作：update_design | intentional | investigate

## 建议
- [ ] {操作项}
```

---

## 3. 历史债务提升算法

### 3.1 提升条件检查

```
对每个 status="historical_debt" 的 CR Finding：

1. 跨度检查：
   - 在 docs/cr/findings/index.json 中查找同一 canonicalFindingId
   - 计算首次出现日期距今天数
   - 计算出现轮数（跨多少次 CR）

2. 条件判定：
   IF (出现轮数 >= 3) OR (存在天数 >= 7)：
     IF severity IN (P0, P1)：
       IF upstreamImpact.detected = true：
         → 标记为"可提升"
       ELSE：
         → 先执行上溯影响分析，再判定
     ELSE (P2)：
       → 不提升（P2 不提升）
   ELSE：
     → 继续观察
```

### 3.2 提升后状态更新

```
原 CR Finding：
  status: "historical_debt" → "promoted_for_upstream_fix"
  追加 note: "已提升为 {R/D-XX-NNN} 于 {ISO 8601}"

新上游 Finding：
  upstreamSource.promotedFrom = "historical_debt"
  upstreamSource.originalSeverity = 原 severity
  upstreamSource.promotedAt = ISO 8601
```

### 3.3 上游修复后

```
上游 Finding 验收 PASS 后：
  原 CR Finding status: "promoted_for_upstream_fix" → "resolved_by_upstream"
  追加 note: "上游修复完成于 {ISO 8601}，详见 {R/D-XX-NNN} verdict"

后续 CR 冷启动时：
  该 historical_debt 不再出现在"已知背景"中（已解决）
```

---

## 4. 精简重审模式

当 ARR/ADR 因上溯影响分析被重开时，使用精简模式：

### 4.1 精简 vs 完整

| 维度 | 完整 ARR/ADR | 精简重审 |
|------|-------------|---------|
| 审阅范围 | 全文 | 仅受影响段落 |
| 模型数 | 3 模型 | 原发现模型 + Claude（至少 2） |
| 维度覆盖 | 全部维度 | 仅相关维度 |
| 产物 | 完整 Registry | 追加到现有 Registry |
| 闭环 | 全部 🔴 | 仅新增 🔴 |

### 4.2 精简模式触发

```
IF 重开原因 = "CR 上溯影响"：
  IF 新增 Finding 数 <= 3：
    → 使用精简模式
  ELSE：
    → 使用完整模式（重大遗漏，值得完整重审）
```

---

## 5. 集成规范

### 5.1 CR 聚合流程中插入上溯分析

CR 聚合流程（`adversarial-cr.md` 阶段一）新增步骤：

```
现有：三模型输出 → 合并去重 → 交叉验证 → Registry → 写入文件
新增（在交叉验证后、写入文件前）：
  5.5 上溯影响分析
    a. 逐条 Finding 执行分类（prd_gap / design_gap / both / none）
    b. 逐条生成 upstreamImpact（若有）
    c. 汇总上溯发现
    d. 检查历史债务提升条件
    e. 若有上溯发现 → 展示给用户 → 等待确认
    f. 用户确认后 → 更新 Registry → 写入文件
    g. 若需重开上游审阅 → 更新 state 文件
```

### 5.2 DEV→CR 流程中插入漂移检测

```
现有：DEV 完成 → 测试通过 → CR
新增（DEV 完成后、CR 前）：
  2.5 Spec 漂移检测
    a. 读取设计文档
    b. 对比 git diff
    c. 生成漂移报告（若有漂移）
    d. 若有漂移 → 展示给用户 → 等待选择
    e. 若选 A（继续 CR）→ 漂移作为背景注入 CR Reviewer prompt
    f. 若选 B（更新设计）→ 暂停流水线
    g. 若选 C（有意漂移）→ 标记后继续
```
