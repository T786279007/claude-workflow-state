---
description: 零配置模型路由 — DEV阶段自动检测前后端变更并分发到对应模型，审阅阶段保持完整多模型覆盖
globs: *
alwaysApply: true
inclusion: always
---

# 零配置模型路由（DEV 阶段专用）

> 关联：`pipeline.md` `adversarial-cr.md`
> 协议：`docs/pipeline/model-routing-protocol.md`
> Schema：`docs/pipeline/schemas.md`（devRouting）

---

## TL;DR

DEV 阶段自动检测 git diff 的文件类型，将前端变更路由到 Gemini、后端变更路由到 Codex、全栈并行。**路由仅作用于 STAGE_4_DEV，所有审阅阶段（ARR/ADR/CR）保持完整多模型覆盖不变。**

---

## 0. 黄金法则

> ⚠️ **路由仅作用于 STAGE_4_DEV。** ARR/ADR/CR 的多模型对抗式覆盖不可因路由而弱化。

---

## 1. 触发

STAGE_4_DEV 开始时自动触发。Claude 在开始开发前自动检测变更领域并路由。

用户也可以显式指定：
- `/pipeline dev --model gemini` → 强制使用 Gemini
- `/pipeline dev --model codex` → 强制使用 Codex
- `/pipeline dev --model claude` → 强制使用 Claude 单独开发

---

## 2. 文件分类算法

### 2.1 前端信号

文件被判定为"前端"当满足以下任一条件：

| 信号 | 检测方式 |
|------|---------|
| 路径含 `frontend/src/` | 绝对路径或相对路径匹配 |
| 后缀为 `.tsx` `.jsx` `.css` `.scss` `.less` | 文件扩展名匹配 |
| 路径含 `components/` `pages/` `hooks/` `styles/` | 目录名匹配（在 frontend 上下文中） |
| 从 react / @arco-design / antd / vue 导入 | `rg "from ['\"]react|@arco|antd|vue"` |
| 路径含 `vite.config` `index.html` | 构建配置文件 |

### 2.2 后端信号

文件被判定为"后端"当满足以下任一条件：

| 信号 | 检测方式 |
|------|---------|
| 路径含 `backend/src/` | 绝对路径或相对路径匹配 |
| 后缀为 `.ts`（不含 `.tsx`）且在 backend 目录下 | 扩展名 + 路径组合 |
| 路径含 `controllers/` `services/` `routes/` `middleware/` `repositories/` | 目录名匹配（在 backend 上下文中） |
| 从 express / prisma / pg / mysql2 导入 | `rg "from ['\"]express|@prisma|pg|mysql"` |
| 路径含 `prisma/schema.prisma` | Prisma schema 文件 |
| 路径含 `docker-compose` `Dockerfile` `package.json` | 基础设施文件 |

### 2.3 配置/基础设施

归入后端。敏感配置变更（.env / secrets）额外标记为"需 Claude 审核"。

### 2.4 无法判定

若文件不匹配任何信号 → 归入 `backend`（保守默认），由 Claude 审核。

---

## 3. 路由决策

### 3.1 路由表

| 领域判定 | DEV 主模型 | 监督模型 | 模式 |
|---------|-----------|---------|------|
| `frontend` | Gemini | Claude | Gemini 主导开发，Claude 验证是否符合设计 |
| `backend` | Codex | Claude | Codex 主导开发，Claude 验证架构一致性 |
| `fullstack` | Gemini（前端文件）+ Codex（后端文件）并行 | Claude | 两个独立代理并行，Claude 验证跨层契约 |
| `config` | Claude | — | Claude 单独处理（配置变更敏感度高） |

### 3.2 安全覆盖规则

以下情况**忽略路由**，强制 Claude 主导 DEV：

| 条件 | 理由 |
|------|------|
| riskLevel = `critical` | 安全/资金/数据删除，不可委托 |
| 涉及权限/认证/授权代码变更 | 安全敏感，需 Claude 业务感知 |
| 涉及数据库 migration 且不可回滚 | 数据安全，需人工级别谨慎 |
| Tier 3 + domain = `fullstack` | 最高质量要求 |

---

## 4. 并行编排（fullstack 模式）

### 4.1 流程

```
STAGE_4_DEV fullstack 模式：

1. Claude 分析 git diff
   → 拆分为 frontendFiles[] 和 backendFiles[]

2. 并行下发（使用 delegate_to_agent）：
   delegate_to_agent(agent_type="gemini",
     task="实现前端变更：
           文件：{frontendFiles}
           设计文档：docs/plans/{module}.md
           要求：TDD，测试覆盖，不修改后端接口契约")

   delegate_to_agent(agent_type="codex",
     task="实现后端变更：
           文件：{backendFiles}
           设计文档：docs/plans/{module}.md
           要求：TDD，测试覆盖，API 契约对齐设计文档")

3. Claude 等待双方完成（活体检测协议，不设死线）

4. Claude 集成验证：
   a. API 契约对齐检查：
      - 前端调用的 API 端点是否都在后端实现了？
      - 前端发送的请求体类型是否匹配后端接收类型？
      - 前端期望的响应体类型是否匹配后端返回类型？
   b. 类型一致性检查：
      - shared types 是否前后端一致？
   c. 集成测试：
      - 运行 cross-layer 集成测试（如有）
   d. 端到端验证：
      - 如有可能，启动应用验证关键流程

5. 通过 → STAGE_5_CR_REVIEW（完整四模型）
6. 集成问题 → Claude 修复（单模型）或重新委派特定代理
```

### 4.2 集成问题处理

```
集成验证发现问题时：

1. Claude 分析问题归属：
   - 前端问题 → 委派 Gemini 修复
   - 后端问题 → 委派 Codex 修复
   - 契约不一致 → Claude 决定以哪方为准，更新另一方
   - 类型不一致 → Claude 直接修复（通常是小改动）

2. 修复后重新集成验证
3. 最多 2 轮集成修复循环
4. 超限 → Claude 接管全部剩余工作
```

---

## 5. DEV 完成后记录

DEV 阶段完成后，在 state 文件中记录路由信息：

```json
{
  "artifacts": {
    "devRouting": {
      "detectedDomain": "fullstack",
      "primaryModel": "Gemini+Codex",
      "rationale": "检测到 8 个前端文件 + 12 个后端文件",
      "filesByDomain": {
        "frontend": ["frontend/src/pages/CoefficientAllocation/index.tsx", "..."],
        "backend": ["backend/src/services/coefficientService.ts", "..."]
      },
      "parallelMode": true,
      "integrationIssues": 0,
      "integrationRetries": 0
    }
  }
}
```

---

## 6. 模型不可用降级

| 场景 | 降级方式 |
|------|---------|
| Gemini 不可用 + 前端任务 | Claude 接管前端 DEV |
| Codex 不可用 + 后端任务 | Claude 接管后端 DEV |
| Gemini + Codex 均不可用 + fullstack | Claude 独立完成全部 DEV |
| Claude 不可用 | 流水线中断，等待恢复（Claude 是主控，不可替代） |

降级记录写入 state.degradationLog，最终报告标注。

---

## 7. 参考文件

| 文件 | 用途 |
|------|------|
| `docs/pipeline/model-routing-protocol.md` | 详细协议：检测算法、并行编排、集成验证 |
| `docs/pipeline/schemas.md` | devRouting Schema |
| `.claude/rules/pipeline.md` | STAGE_4_DEV 路由子节 |
