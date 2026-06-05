---
description: 项目协作规则与栈说明（电信员工营销绩效管理系统）
globs: *
alwaysApply: true
inclusion: always
---

## Claude 协作规则

统一命名：本项目当前协作状态入口是 `0_AGENT_WORKFLOW.md`；历史旧称 `AGENT_WORKFLOW.md` 均指向该文件，不再单独创建或维护同名副本。该文件现在是薄索引，完整历史按其中归档路径检索。

1. 开始任何工作前，先读 `0_AGENT_CONTEXT.md` 和 `0_AGENT_WORKFLOW.md` 薄索引；只有审计、冲突排查、历史决策或未关闭 P0 复核时，才按索引用 `rg` 定点检索归档。
2. 在修改代码前，必须在 `0_AGENT_WORKFLOW.md` 追加一条带时间戳的 3-5 行 "Claude 开始任务"短记录。
3. 完成代码修改后，必须在 `0_AGENT_WORKFLOW.md` 追加一条带时间戳的 3-5 行 "Claude 开发完成"短记录，并链接详细报告或验证证据。
3a. **开发完成预检清单（🔒 强制，写入前逐项确认）**：
    在向 `0_AGENT_WORKFLOW.md` 追加"开发完成"记录前，必须按序完成以下检查，缺一不可：
    
    □ 1. 本功能是否为 Tier 1 原型/探索？（若是 → 标记 `⚠️ Tier 1 — 未经过对抗式CR` 后允许写入）
    □ 2. 本功能是否仅单文件 typo/注释/配置值修改（< 10 行）？（若是 → 标注豁免原因后允许写入）
    □ 3. 四模型对抗式 CR 是否已完成？（Claude + Codex + Gemini + OpenCode 全部参与）
    □ 4. CR Finding Registry 是否已写入 `docs/cr/findings/YYYY-MM-DD-{module}-registry.json`？
    □ 5. `docs/cr/findings/index.json` 是否已更新（包含当前模块条目）？
    □ 6. 所有 P0 是否已修复 + 验收通过？所有 P1 是否有明确结论？
    □ 7. 流水线状态文件 `docs/pipeline/state-{module}.json` 的 STAGE_5_CR_REVIEW 是否为 `done`？
    
    **以上任一项不满足 → 禁止追加"开发完成"记录。CR 未完成视为功能未完成。**
    **此清单由 `scripts/hooks/pre-write-cr-gate.sh` 技术强制兜底：Write "开发完成" 到 workflow 文件时自动校验 CR 产物。**
4. 若薄索引或归档命中与本轮任务相关的 Codex 审阅意见，必须逐条回应并记录处理结果后再结束任务。
5. 严禁删除归档历史文件；主 `0_AGENT_WORKFLOW.md` 只有在先归档完整快照后才可再次压缩。
6. 代码已变更但未更新 `0_AGENT_WORKFLOW.md`，视为严重错误。
7a. **对抗式需求审阅（ARR，🔒 三模型强制 + 轻量闭环）**：Tier 2/3 需求文档（`docs/prd/`）完成后、开始方案设计前，必须执行 Claude + Gemini + OpenCode 三模型独立审阅 → 交叉验证 → Requirements Finding Registry。严重级为需求专属：🔴需求缺陷（必须修改+验收）/ 🟡需求风险 / 🔵需求建议 / ⚪遗漏项。仅🔴进入轻量修复闭环（需求方修改文档 → 原发现模型验收），不循环重审。ARR 未完成视为需求未完成。仅单页面 UI 调整、纯样式修改（无新增功能逻辑）可豁免。Tier 1 快速原型可跳过，但必须标记 `⚠️ 未经过对抗式需求审阅`。完整规则详见 `.claude/rules/adversarial-rr.md`。
7b. **对抗式设计审阅（ADR，🔒 三模型强制 + 轻量闭环）**：Tier 2/3 设计文档（`docs/plans/*.md`）完成后、开始编码前，必须执行 Claude + Gemini + OpenCode 三模型独立审阅 → 交叉验证 → Design Finding Registry。严重级为设计专属：🔴设计缺陷（必须修改+验收）/ 🟡设计风险 / 🔵设计建议 / ⚪遗漏项。仅🔴进入轻量修复闭环（设计者修改文档 → 原发现模型验收），不循环重审。ADR 未完成视为设计未完成。仅单页面 UI 调整、纯样式修改、单文件配置值变更（< 30 行预期代码改动）可豁免。Tier 1 快速原型可跳过，但必须标记 `⚠️ 未经过对抗式设计审阅`。完整规则详见 `.claude/rules/adversarial-dr.md`。
7c. **对抗式代码审阅（CR，🔒 四模型强制 + 🔄 自动闭环循环）**：Tier 2/3 开发在宣称"开发完成"前，必须执行 Claude + Codex + Gemini + OpenCode 四模型独立审阅 → 交叉验证 → Finding Registry。四模型全部强制参加，不按业务类型选择性参与。0 findings 也要记录自检范围。**P0/P1 确认后自动下发 Codex TDD 修复 → 修复完成后自动重跑 CR → 循环至本轮无新 P0/P1 收敛。** CR 未完成视为功能未完成，不得追加"开发完成"记录。仅单文件 typo/注释/配置值修改（< 10 行）可豁免。Tier 1 快速原型可跳过，但必须标记 `⚠️ 未经过对抗式CR` 且禁止直接合入 main。完整规则详见 `.claude/rules/adversarial-cr.md`。
8. **子Agent等待协议（强制）**：主 Agent 不得主动终止或放弃子 Agent 任务。子 Agent（Codex/Gemini/OpenCode）可能耗时 5-30 分钟，必须持续轮询 `get_delegation_status` 直到任务自然完成。完整规则详见 `~/.claude/rules/common/codex-delegate-rule.md` 中的「子 Agent 任务等待协议」章节。
9. **流水线编排（Pipeline，🔒 自动推进 + 👤 三门禁确认）**：Tier 2/3 开发使用统一编排层自动推进 ARR→ADR→CR→合入全流程。状态持久化 `docs/pipeline/state-{module}.json`，支持断点续跑。用户在三确认点介入：G1(需求确认)/G2(方案确认)/G3(合入确认)。模型不可用自动降级不阻塞。编排层只推进不创作——内容由各阶段内部产生。完整规则详见 `.claude/rules/pipeline.md` 和 `docs/plans/2026-06-05-pipeline-orchestration-layer.md`。
    **默认行为（2026-06-05 起）**：Tier 2/3 开发任务不再依赖手动 `/pipeline:go` 触发。Claude 在追加"开始任务"到 workflow 后，自动创建或恢复 `docs/pipeline/state-{module}.json`，从 STAGE_4_DEV 或当前断点开始。状态文件是 CR 完成的最权威证据——`STAGE_5_CR_REVIEW.status = "done"` 是 Layer 3 hook 放行"开发完成"写入的必要条件。详见 `docs/pipeline/AUTO_START.md`。
9a. **智能入口（`/pipeline:go`）**：一个命令自动分析任务意图、检测已有产物、匹配 Tier 分层、规划需跳过的阶段。替代手动逐阶段触发。详见 `.claude/rules/pipeline-go.md`。
9b. **状态机操作（back/cancel/jump-to）**：流水线运行中支持回退到上一阶段、取消当前运行、跳转到任意阶段。产物自动归档到 `docs/pipeline/archive/`。详见 `.claude/rules/pipeline-state-machine.md`。
9c. **Spec 进化（CR→PRD/Design 反馈）**：CR 聚合后自动执行上溯影响分析，发现 PRD/设计缺口时提议重开 ARR/ADR。DEV 完成后自动检测代码实现与设计文档的漂移。跨 3 轮 CR 的历史债务自动提升为正式上游 Finding。详见 `.claude/rules/spec-evolution.md`。
9d. **模型路由（DEV 阶段专用）**：DEV 阶段自动检测前后端变更并分发到对应模型（前端→Gemini，后端→Codex，全栈→并行）。审阅阶段（ARR/ADR/CR）保持完整多模型覆盖不变。详见 `.claude/rules/model-routing.md`。

---

## 项目栈

- **Backend**: TypeScript + Express/tsx + Prisma + PostgreSQL（当前分支 `codex/postgresql-migration` 正在从 SQLite 迁移到 PostgreSQL）
- **Frontend**: Vite + React + TypeScript + Vitest
- **测试**: backend 用 `tsx --test`，frontend 用 vitest

## 开发约定

- 数据库 schema 改动必须走 Prisma migration（`prisma migrate dev`），禁止手改 SQL
- 后端测试用 `--test-concurrency=1`，串行执行避免数据库竞态
- 任何跨 backend/frontend 的接口变更，先改 backend 类型，再同步 frontend
- 涉及数据迁移脚本（`prisma/scripts/migrate-*.ts`）必须先在备份库验证再跑生产

## 技能使用分层

本项目已安装大量技能，部分与项目强制规则存在冲突。采用三层模型管理，详见 `.claude/rules/skill-layered-usage.md`：

| 层级 | 场景 | 可用技能 | 对抗式需求审阅(ARR) | 对抗式设计审阅(ADR) | 对抗式CR | 合入main |
|------|------|---------|:---------:|:---------:|:---------:|---------|
| Tier 1 | 原型/探索 | `/do` `/dev` `/omo` | 跳过（标记⚠️） | 跳过（标记⚠️） | 跳过（标记⚠️） | 禁止 |
| Tier 2 | 日常开发 | `tdd` `debug` `verify` | 三模型强制 | 三模型强制 | 四模型强制 | 需升级Tier 3 |
| Tier 3 | 正式交付 | 同Tier 2 | 三模型强制 | 三模型强制 | 四模型强制 | 允许 |
