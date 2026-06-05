# Pipeline Go 协议

> 本文档是 `.claude/rules/pipeline-go.md` 的补充协议，包含详细分析矩阵、决策树、边界条件和集成规范。
> 流水线执行时按需读取；日常对话不加载。

---

## 1. 完整分析矩阵

### 1.1 taskType × 关键词映射

```
feature:
  含: add, create, new, build, implement, develop, 新增, 创建, 实现, 开发, 功能, feature
  不含: fix, bug, refactor, config, explore, prototype

bugfix:
  含: fix, bug, repair, crash, error, exception, 修复, 修, 报错, 异常, 崩溃, 问题
  不含: feature, add, new, refactor

refactor:
  含: refactor, restructure, clean, extract, split, reorganize, 重构, 清理, 拆分, 提取, 整理
  不含: fix, bug, feature, add, new

config:
  含: config, env, setting, parameter, environment variable, 配置, 环境变量, 参数, 设置
  不含: fix, feature, refactor (except purely config refactoring)

exploration:
  含: explore, PoC, prototype, spike, try, investigate, 探索, 原型, 试试, 看看, 研究
```

### 1.2 complexity × 信号矩阵

```
simple:
  - 单文件变更
  - 单函数修改
  - typo / 注释 / 格式化
  - 单行或几行代码变更
  - 用户明说"很简单"/"小改动"/"改一下"

medium:
  - 2-5 文件变更
  - 单模块内变更
  - 新增单个组件/服务/函数
  - 修改现有功能但不改变接口

complex:
  - >5 文件变更
  - 跨模块变更（frontend + backend）
  - 新增 schema / 数据库表
  - 新增 API 端点
  - 新增完整功能
  - 涉及数据迁移
  - 用户明说"复杂"/"大功能"
```

### 1.3 riskLevel × 关键词矩阵

```
low: 默认值，无以下信号时
medium: 含 batch/批量/import/导入/export/导出/全量/所有用户/批量操作
high: 含 auth/权限/鉴权/security/安全/密码/token/认证/授权
      OR 含 money/金额/计费/资金/支付/扣款
      OR 含 data-delete/删除数据/批量删除/truncate/drop
      OR 含 migration/迁移/数据迁移/schema变更/DB变更
critical:
  含 critical/崩溃/P0/阻断/生产事故/线上故障/宕机
  OR 同时命中 high 的 3+ 个信号
```

---

## 2. 产物检测详细流程

### 2.1 module 名推断算法

```
输入: 用户自然语言任务描述
输出: 推断的 module 名

算法:
1. 提取中文关键名词（如"系数分配"、"人员更新"、"特殊奖励"）
2. 映射到英文 slug：
   - 系数分配 → coefficient-allocation
   - 人员更新 → personnel-update
   - 特殊奖励 → special-reward
   - 部门奖励 → dept-reward
   - 员工工作台 → employee-workbench
   - 分支包对账 → branch-package-reconciliation
   - 未知 → 询问用户或在 docs/prd/ 中搜索匹配

3. 在 docs/prd/ 目录搜索匹配文件：
   ls docs/prd/*{slug}*.md
   
4. 若找到 → 使用该 module
5. 若未找到 → 使用推断 slug，标记为"新模块"
```

### 2.2 Registry 匹配

```
读取 docs/arr/findings/index.json → modules[moduleName]
读取 docs/adr/findings/index.json → modules[moduleName]
读取 docs/cr/findings/index.json → modules[moduleName]
```

### 2.3 state 文件检测

```
检测 docs/pipeline/state-{module}.json 是否存在
若存在 → 读取 currentStage 和 pipelineStatus
若 pipelineStatus = "active" → 提示"发现活跃的流水线运行"
若 pipelineStatus = "cancelled" → 询问恢复还是重建
若 pipelineStatus = "completed" → 提示"该模块流水线已完成"
```

---

## 3. 起始点判定决策树

```
开始
├─ pipelineStateExists 且 pipelineStatus="active"？
│  └─ YES → 显示当前状态，询问："检测到活跃流水线。从 {currentStage} 继续？[Y/N]"
│     ├─ Y → startAt = currentStage（断点续跑）
│     └─ N → 取消或重建
│
├─ prdExists？
│  ├─ NO → startAt = STAGE_0_RR_GENERATE（从头开始）
│  └─ YES →
│     ├─ arrRegistryExists？
│     │  ├─ NO → startAt = STAGE_1_ARR_REVIEW
│     │  └─ YES → arrRegistryHasOpenDefects？
│     │     ├─ YES → startAt = STAGE_1_ARR_REVIEW（重新审阅）
│     │     └─ NO →
│     │        ├─ designExists？
│     │        │  ├─ NO → startAt = STAGE_2_DR_GENERATE
│     │        │  └─ YES →
│     │        │     ├─ adrRegistryExists？
│     │        │     │  ├─ NO → startAt = STAGE_3_ADR_REVIEW
│     │        │     │  └─ YES → adrRegistryHasOpenDefects？
│     │        │     │     ├─ YES → startAt = STAGE_3_ADR_REVIEW（重新审阅）
│     │        │     │     └─ NO →
│     │        │     │        ├─ crRegistryExists？
│     │        │     │        │  ├─ NO → startAt = STAGE_4_DEV
│     │        │     │        │  └─ YES → crHasOpenP0P1？
│     │        │     │        │     ├─ YES → startAt = STAGE_5_CR_FIX_LOOP
│     │        │     │        │     └─ NO → startAt = STAGE_4_DEV（新功能迭代）
```

---

## 4. 边界条件

### 4.1 无法确定 module 名

```
若从任务描述无法提取明确 module 名：
1. 扫描 docs/prd/ 目录列出所有已有 PRD
2. 询问："这个任务关联哪个模块？[1] {module1} [2] {module2} [3] 新模块（请输入名称）"
3. 等待用户选择
```

### 4.2 任务描述过于模糊

```
若任务描述 < 5 个词且无明确技术信号：
1. 不要猜测
2. 追问 2-3 个澄清问题：
   - 是修 bug 还是加新功能？
   - 涉及前端还是后端？
   - 大致改动范围？
3. 得到足够信息后再继续分析
```

### 4.3 同时涉及多个模块

```
若任务描述涉及 2+ 个独立模块（如"重构系数分配和人员更新"）：
1. 拆分为独立任务
2. 为每个模块生成独立的 PipelinePlan
3. 询问："检测到涉及 {N} 个模块。建议分次执行。[1] 先执行 {module1} [2] 先执行 {module2} [3] 全部并行"
```

### 4.4 Tier 1 警告

```
若判定为 Tier 1：
1. 在 PipelinePlan 显式标注：
   ⚠️ Tier 1 — 跳过对抗式审阅，禁止合入 main
2. 若用户说"但我要合入 main"：
   → 自动升级为 Tier 2（覆盖 complexity/riskLevel 判定）
```

---

## 5. 输出格式规范

### 5.1 终端输出模板

```
📋 流水线计划

模块：{module}
分层：{tier} | 风险：{riskLevel} | 领域：{domain} | 类型：{taskType}
预估耗时：{estimatedDuration} | 起始点：{startAt}

阶段规划：
  {每个阶段一行，格式：}
  {状态图标} {阶段名} → {状态}（{原因}）

  状态图标映射：
    ✅ 已完成/跳过
    ▶️  即将开始
    ⏳ 待执行
    🔒 用户确认点

已有产物：
  {每行一个文件路径}

⚠️ 警告：
  {每行一个}

操作：
  [Y] 确认并开始  [M] 修改参数  [N] 取消
```

### 5.2 PipelinePlan JSON Schema（写入 state 文件）

```json
{
  "pipelinePlan": {
    "module": "string",
    "tier": "Tier1|Tier2|Tier3",
    "taskType": "feature|bugfix|refactor|config|exploration",
    "complexity": "simple|medium|complex",
    "domain": "frontend|backend|fullstack",
    "riskLevel": "low|medium|high|critical",
    "startAt": "stage_enum",
    "estimatedDuration": "string",
    "generatedAt": "ISO 8601",
    "stages": [
      {
        "stage": "stage_enum",
        "status": "skipped|pending",
        "reason": "string"
      }
    ],
    "artifacts": {
      "existing": ["string"],
      "toCreate": ["string"]
    },
    "warnings": ["string"]
  }
}
```

---

## 6. 确认后执行流程

```
用户确认后：

1. 写入 state 文件：
   - 从 docs/pipeline/state-template.json 复制模板
   - 填充 pipelineId（新 UUID v4）
   - 填充 module / tier
   - currentStage → plan.startAt
   - 所有 skipped 阶段 status → "skipped"，填写 skipReason
   - pipelineStatus → "active"
   - createdAt / updatedAt → now
   - 记录 PipelinePlan

2. 添加 history 条目：
   { transition: "IDLE→{startAt}", timestamp: now, trigger: "user_confirm" }

3. 创建 docs/pipeline/ 目录（如不存在）

4. 写入文件：docs/pipeline/state-{module}.json

5. 输出确认消息

6. 开始执行 startAt 阶段：
   - 读取对应阶段的规则文件
   - 按标准流程推进
```

---

## 7. 修改参数模式

用户输入"M"或"修改"时：

```
允许修改的参数：
  - tier: "改成 Tier3"
  - startAt: "从 CR 开始"
  - 跳过阶段: "跳过 ARR"
  - 恢复阶段: "ARR 也跑一下"

不支持的操作：
  - 修改 module（需重新分析）

修改后重新生成 PipelinePlan 并展示。
```
