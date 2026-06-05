---
description: 技能分层使用模型 — 解决项目规则与已安装技能的冲突，按三层（原型/开发/交付）明确技能使用边界
globs: *
alwaysApply: true
inclusion: always
---

# 技能分层使用模型

## 背景

本项目已安装 100+ 技能，其中 `/do`、`/dev`、`/omo`、`subagent-driven-development` 等开发编排技能各有自己的审阅流程、状态管理和代理调用方式，与项目强制规则（对抗式 CR + workflow 记录）存在冲突。

分层模型将这些技能分为三个使用层，按任务性质选择对应层级，明确边界。

---

## 三层模型

```
┌──────────────────────────────────────────────────────┐
│ Tier 3: 正式交付（PR / 合并 / 发布）                  │
│  → 必须走完整四模型对抗式 CR + P0 全修复              │
│  → 来自 Tier 1 的代码必须先补 CR 再升级               │
├──────────────────────────────────────────────────────┤
│ Tier 2: 日常开发（功能 / Bug 修复 / 重构）            │
│  → 需求文档完成后：对抗式需求审阅（ARR）三模型强制       │
│  → 设计文档完成后：对抗式设计审阅（ADR）三模型强制       │
│  → 开发完成后：对抗式 CR 四模型强制                      │
│  → CCG 质量门作为 CR 预检                                │
│  → 完整 workflow 记录                                    │
├──────────────────────────────────────────────────────┤
│ Tier 1: 快速原型 / 探索（throwaway / spike）          │
│  → 可跳过对抗式 CR                                    │
│  → 必须标记 ⚠️ 未经过对抗式CR                         │
│  → 不能直接合入 main                                  │
└──────────────────────────────────────────────────────┘
```

---

## Tier 1：快速原型 / 探索

### 适用场景
- 探索性工作（"看看这个方案是否可行"）
- 快速原型（用完即弃）
- 单文件小改动（< 30 行，非关键路径）
- 学习和理解代码库

### 可用技能
| 技能 | 用途 | 注意事项 |
|------|------|---------|
| `/do` | 结构化功能开发 | 完成后不触发对抗式 CR |
| `/dev` | 端到端开发工作流 | 其内部 CR 不替代对抗式 CR |
| `/omo` | 多代理编排 | 路由式，最小代理集 |
| `codeagent` | 单任务代码生成 | 直接 Bash 调用 |

### 规则
1. **可跳过对抗式 CR**
2. **必须**在 `0_AGENT_WORKFLOW.md` 记录并追加 `⚠️ Tier 1 — 未经过对抗式CR`
3. **禁止**直接合入 main 或创建 PR
4. 如需转为正式代码，必须先升级到 Tier 3

### Workflow 记录格式（简化版）
```
### YYYY-MM-DD HH:mm CST - Claude 操作：Tier 1 [任务名]
- 技能: [/do | /dev | /omo]
- 改动: [简述]
- ⚠️ Tier 1 — 未经过对抗式ARR/ADR/CR
```

---

## Tier 2：日常开发

### 适用场景
- 常规功能开发
- Bug 修复
- 重构
- 任何会进入 PR 的代码

### 可用技能
| 技能 | 用途 | 触发时机 |
|------|------|---------|
| `test-driven-development` | TDD 循环 | 新功能 / Bug 修复 |
| `systematic-debugging` | 根因分析 | 遇到 Bug / 测试失败 |
| `verification-before-completion` | 验证门 | 声称完成前 |
| `code-review` (`/code-review`) | 快速审阅 | 小改动 |
| `security-review` (`/security-review`) | 安全扫描 | 安全相关改动 |

### 不可用技能
- `/do`、`/dev`、`/omo` — 这些走 Tier 1，其内部审阅无法替代对抗式 CR

### 规则
1. **必须**在设计文档完成后执行三模型对抗式设计审阅（ADR，见 `adversarial-dr.md`）
2. **必须**在开发完成后执行四模型对抗式 CR（见 `adversarial-cr.md`）
3. **必须**完整 workflow 记录
4. CCG 质量门（`/verify-quality`、`/verify-security`）作为对抗式 CR 的**预检**，减少 CR 负担
5. 完成标准按项目 `CLAUDE.md` 分级（小/中/大改动）

### 流程
```
需求文档 (docs/prd/*.md)
  → 对抗式需求审阅 ARR 三模型 (adversarial-rr.md)
  → 🔴需求缺陷修复闭环
  ↓
设计文档 (docs/plans/*.md)
  → 对抗式设计审阅 ADR 三模型 (adversarial-dr.md)
  → 🔴设计缺陷修复闭环
  ↓
writing-plans → TDD (test-driven-development)
  → CCG 预检 (/verify-quality + /verify-security，非阻塞)
  → 对抗式 CR 四模型 (adversarial-cr.md)
  → P0 修复闭环
  → verification-before-completion
  → workflow 记录
```

---

## Tier 3：正式交付

### 适用场景
- PR 合并前
- 发布前最终检查
- Tier 1 代码升级为正式代码
- 资金/安全相关变更

### 规则
1. **必须**完成完整四模型对抗式 CR
2. **必须**所有 P0 问题修复 + 再审阅无新 P0
3. **必须**完整 workflow 记录 + 审阅报告链接

### Tier 1 → Tier 3 升级路径
```
Tier 1 代码
  → 补完整对抗式 CR（四模型审阅原始 diff）
  → P0 修复闭环
  → 代码可进入 Tier 2/3 流程
```

---

## 代理调用路径统一

无论哪个 Tier，调用外部 AI 代理遵循以下优先级：

| 代理 | 调用方式 | 适用场景 |
|------|---------|---------|
| Codex | `delegate_to_agent(agent_type="codex")` | 开发 + 审阅 |
| Gemini | `delegate_to_agent(agent_type="gemini")` | 审阅（质量/异常/性能视角） |
| OpenCode | `delegate_to_agent(agent_type="open_code")` | 审阅（数据/契约/一致性视角） |
| Claude | 主会话直接执行 | 业务/架构/安全审阅 |

`codeagent-wrapper` CLI 仅限 Tier 1 快速原型中使用（`/do`、`/dev`、`/omo` 内部机制），Tier 2/3 统一使用 `delegate_to_agent`。

---

## CCG 质量门定位

CCG 质量门（`/verify-quality`、`/verify-security`、`/verify-change`、`/verify-module`）不再作为独立的质量检查流程，而是**融入对抗式 CR 流程作为预检**：

```
CCG 预检（非阻塞，发现问题提前修）
  → 对抗式 CR（正式质量门）
```

- CCG 在 CR 之前运行，提前发现并修复低挂果实，减少 CR 噪音
- CCG 结果作为 CR 的参考输入，不影响 CR 独立判断
- CR 仍需完整执行（不可因为 CCG 已跑就跳过 CR 维度）

---

## 决策树

```
收到开发任务
  ├─ 是探索/原型/学习？
  │   └─ Tier 1 → 用 /do /dev /omo，标记 ⚠️
  ├─ 是正式功能/Bug/重构？
  │   └─ Tier 2 → ARR(需求审阅) + ADR(设计审阅) + TDD + 对抗式CR + workflow
  └─ 要合入 main / 发布？
      └─ Tier 3 → ARR + ADR + 完整CR + P0闭环 + 审阅报告
```
