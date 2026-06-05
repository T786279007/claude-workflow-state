# Pipeline JSON Schema 参考

> 本文档是 `docs/plans/2026-06-05-pipeline-orchestration-layer.md` 的附录，包含所有 JSON Schema 定义。
> 流水线执行时按需读取；日常对话不加载。

---

## 1. PipelineState Schema（持久化状态文件）

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["pipelineId", "module", "tier", "createdAt", "updatedAt", "currentStage", "stages", "artifacts", "userConfirmations"],
  "properties": {
    "pipelineId": {
      "type": "string",
      "description": "UUID v4，唯一标识本次流水线运行"
    },
    "module": {
      "type": "string",
      "description": "模块名，如 'coefficient-allocation'、'personnel-update-import'"
    },
    "tier": {
      "enum": ["Tier1", "Tier2", "Tier3"],
      "description": "分层级别，决定哪些阶段可跳过"
    },
    "pipelineStatus": {
      "enum": ["active", "cancelled", "completed", "archived"],
      "description": "流水线整体状态。active=运行中, cancelled=用户取消, completed=DONE, archived=被更新的运行取代",
      "default": "active"
    },
    "createdAt": { "type": "string", "format": "date-time" },
    "updatedAt": { "type": "string", "format": "date-time" },
    "currentStage": {
      "enum": [
        "IDLE", "STAGE_0_RR_GENERATE", "STAGE_1_ARR_REVIEW",
        "STAGE_G1_CONFIRM", "STAGE_2_DR_GENERATE", "STAGE_3_ADR_REVIEW",
        "STAGE_G2_CONFIRM", "STAGE_4_DEV", "STAGE_5_CR_REVIEW",
        "STAGE_5_CR_FIX_LOOP", "STAGE_6_TR_REVIEW", "STAGE_G3_CONFIRM", "DONE"
      ]
    },
    "stages": {
      "type": "object",
      "description": "每个阶段的运行时状态，key 为阶段枚举值",
      "additionalProperties": {
        "type": "object",
        "required": ["status"],
        "properties": {
          "status": {
            "enum": ["pending", "ready", "running", "awaiting_user", "done", "skipped", "failed", "degraded", "superseded", "cancelled", "jumped"]
          },
          "startedAt": { "type": ["string", "null"], "format": "date-time" },
          "completedAt": { "type": ["string", "null"], "format": "date-time" },
          "degradedModels": {
            "type": "array",
            "items": { "enum": ["Claude", "Codex", "Gemini", "OpenCode"] }
          },
          "error": { "type": ["string", "null"] },
          "retryCount": { "type": "integer", "minimum": 0, "default": 0 },
          "skipReason": { "type": "string", "description": "仅 status=skipped 时填写" }
        }
      }
    },
    "artifacts": {
      "type": "object",
      "required": ["prd", "arrRegistry", "design", "adrRegistry", "codeDiff", "crRegistry", "crFixPackages", "trRegistry"],
      "properties": {
        "prd": {
          "type": "object",
          "required": ["path", "generatedAt"],
          "properties": {
            "path": { "type": ["string", "null"] },
            "generatedAt": { "type": ["string", "null"], "format": "date-time" },
            "source": {
              "enum": ["generated", "manual", "null"],
              "description": "generated=Stage 0 产出, manual=用户手动编写"
            }
          }
        },
        "arrRegistry": {
          "type": "object",
          "required": ["path", "generatedAt"],
          "properties": {
            "path": { "type": ["string", "null"] },
            "generatedAt": { "type": ["string", "null"], "format": "date-time" },
            "openDefectCount": { "type": "integer", "description": "open 🔴 数量" }
          }
        },
        "design": {
          "type": "object",
          "required": ["path", "generatedAt"],
          "properties": {
            "path": { "type": ["string", "null"] },
            "generatedAt": { "type": ["string", "null"], "format": "date-time" },
            "source": { "enum": ["generated", "manual", "null"] }
          }
        },
        "adrRegistry": {
          "type": "object",
          "required": ["path", "generatedAt"],
          "properties": {
            "path": { "type": ["string", "null"] },
            "generatedAt": { "type": ["string", "null"], "format": "date-time" },
            "openDefectCount": { "type": "integer" }
          }
        },
        "codeDiff": {
          "type": "object",
          "properties": {
            "baseRef": { "type": ["string", "null"] },
            "files": { "type": "array", "items": { "type": "string" } },
            "linesAdded": { "type": "integer" },
            "linesRemoved": { "type": "integer" },
            "testCount": { "type": "integer" }
          }
        },
        "crRegistry": {
          "type": "object",
          "required": ["path", "generatedAt"],
          "properties": {
            "path": { "type": ["string", "null"] },
            "generatedAt": { "type": ["string", "null"], "format": "date-time" },
            "roundCount": { "type": "integer", "description": "CR 循环轮数" },
            "openP0": { "type": "integer" },
            "openP1": { "type": "integer" }
          }
        },
        "crFixPackages": {
          "type": "array",
          "items": {
            "type": "object",
            "properties": {
              "fixPackageId": { "type": "string", "pattern": "^FP-\\d{3}$" },
              "status": { "enum": ["pending", "in_progress", "done", "failed"] },
              "verdictPath": { "type": ["string", "null"] }
            }
          }
        },
        "trRegistry": {
          "type": "object",
          "required": ["path", "generatedAt"],
          "properties": {
            "path": { "type": ["string", "null"] },
            "generatedAt": { "type": ["string", "null"], "format": "date-time" },
            "openDefectCount": { "type": "integer" }
          }
        },
        "devRouting": {
          "type": "object",
          "description": "DEV 阶段模型路由记录。仅在 STAGE_4_DEV 完成后填写。",
          "properties": {
            "detectedDomain": { "enum": ["frontend", "backend", "fullstack", "config"] },
            "primaryModel": { "type": "string", "description": "Gemini | Codex | Claude | Gemini+Codex" },
            "supervisorModel": { "type": "string" },
            "rationale": { "type": "string" },
            "filesByDomain": {
              "type": "object",
              "properties": {
                "frontend": { "type": "array", "items": { "type": "string" } },
                "backend": { "type": "array", "items": { "type": "string" } }
              }
            },
            "parallelMode": { "type": "boolean" },
            "safetyOverride": { "type": "boolean", "description": "安全覆盖（强制 Claude 主导）" },
            "safetyOverrideReason": { "type": ["string", "null"] },
            "integrationIssues": { "type": "integer" },
            "integrationRetries": { "type": "integer" },
            "integrationResult": { "enum": ["PASS", "FIXED", "MANUAL"] }
          }
        }
      }
    },
    "userConfirmations": {
      "type": "object",
      "required": ["G1", "G2", "G3"],
      "properties": {
        "G1": { "$ref": "#/$defs/confirmation" },
        "G2": { "$ref": "#/$defs/confirmation" },
        "G3": { "$ref": "#/$defs/confirmation" }
      }
    },
    "archivedStages": {
      "type": "array",
      "description": "被 back / cancel / jump-to 归档的阶段记录",
      "items": {
        "type": "object",
        "required": ["stage", "archivedAt", "reason", "archivePath"],
        "properties": {
          "stage": { "type": "string" },
          "archivedAt": { "type": "string", "format": "date-time" },
          "reason": { "enum": ["back", "cancel", "jump_over", "superseded"] },
          "archivePath": { "type": "string", "description": "docs/pipeline/archive/{pipelineId}/{stage}/" },
          "artifactSnapshot": {
            "type": "object",
            "description": "归档时 artifacts 字段的快照"
          }
        }
      }
    },
    "history": {
      "type": "array",
      "description": "完整的阶段过渡审计追踪",
      "items": {
        "type": "object",
        "required": ["transition", "timestamp", "trigger"],
        "properties": {
          "transition": { "type": "string", "description": "如 IDLE→STAGE_0 或 STAGE_3→STAGE_2(back)" },
          "timestamp": { "type": "string", "format": "date-time" },
          "trigger": { "enum": ["auto", "user_confirm", "user_modify", "retry", "degrade", "manual", "back", "cancel", "jump"] },
          "reason": { "type": "string" }
        }
      }
    },
    "specDriftDetected": {
      "type": "boolean",
      "description": "DEV 完成后是否检测到 Spec 漂移",
      "default": false
    },
    "specDriftReport": {
      "type": ["string", "null"],
      "description": "漂移报告路径，如 docs/pipeline/spec-drift-{module}.md"
    },
    "reopenedStages": {
      "type": "array",
      "description": "因 Spec 进化被重开的阶段记录",
      "items": {
        "type": "object",
        "required": ["stage", "reopenedAt", "reason"],
        "properties": {
          "stage": { "type": "string" },
          "reopenedAt": { "type": "string", "format": "date-time" },
          "reason": { "type": "string" },
          "sourceCrFindingId": { "type": "string", "pattern": "^F-[A-Z]{2}-\\d{3}$" }
        }
      }
    },
    "degradationLog": {
      "type": "array",
      "items": {
        "type": "object",
        "required": ["timestamp", "stage", "reason", "affectedModels"],
        "properties": {
          "timestamp": { "type": "string", "format": "date-time" },
          "stage": { "type": "string" },
          "reason": { "type": "string" },
          "affectedModels": { "type": "array", "items": { "type": "string" } },
          "fallbackAction": { "type": "string" }
        }
      }
    },
    "metrics": {
      "type": "object",
      "properties": {
        "totalDuration": { "type": ["number", "null"], "description": "毫秒" },
        "stageDurations": { "type": "object", "additionalProperties": { "type": "number" } },
        "modelAvailability": {
          "type": "object",
          "properties": {
            "Claude": { "type": "number", "description": "可用率 0-1" },
            "Codex": { "type": "number" },
            "Gemini": { "type": "number" },
            "OpenCode": { "type": "number" }
          }
        },
        "totalRetries": { "type": "integer" }
      }
    }
  },
  "$defs": {
    "confirmation": {
      "type": "object",
      "required": ["status"],
      "properties": {
        "status": { "enum": ["pending", "awaiting", "confirmed", "rejected", "modified"] },
        "timestamp": { "type": ["string", "null"], "format": "date-time" },
        "decision": { "enum": ["confirm", "modify", "reject", null] },
        "comment": { "type": "string", "description": "用户附言" }
      }
    }
  }
}
```

---

## 2. StageTransition Schema（阶段推进事件）

Claude 主控每次推进阶段时产生的内部事件，用于审计追踪。

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["pipelineId", "timestamp", "fromStage", "toStage", "trigger"],
  "properties": {
    "pipelineId": { "type": "string" },
    "timestamp": { "type": "string", "format": "date-time" },
    "fromStage": { "type": "string" },
    "toStage": { "type": "string" },
    "fromStatus": { "enum": ["pending", "ready", "running", "awaiting_user", "done", "skipped", "failed", "degraded"] },
    "toStatus": { "enum": ["ready", "running", "awaiting_user", "done", "skipped", "failed", "degraded"] },
    "trigger": {
      "enum": ["auto", "user_confirm", "user_modify", "retry", "degrade", "manual"],
      "description": "auto=产物就绪自动触发, user_confirm=用户确认后, user_modify=用户修改后重跑, retry=异常重试, degrade=降级推进, manual=Claude手动干预"
    },
    "gateCheckResult": {
      "type": "object",
      "properties": {
        "passed": { "type": "boolean" },
        "checks": { "type": "array", "items": { "type": "object", "properties": {
          "name": { "type": "string" },
          "passed": { "type": "boolean" },
          "detail": { "type": "string" }
        }}}
      }
    },
    "reason": { "type": "string", "description": "推进原因简述" }
  }
}
```

---

## 3. UserConfirmation Schema（用户确认记录）

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["gateId", "timestamp", "decision", "summary"],
  "properties": {
    "gateId": { "enum": ["G1", "G2", "G3"] },
    "timestamp": { "type": "string", "format": "date-time" },
    "decision": { "enum": ["confirm", "modify", "reject"] },
    "comment": { "type": "string", "description": "用户附言/修改说明" },
    "summary": {
      "type": "object",
      "description": "确认时向用户展示的摘要快照",
      "properties": {
        "findingsSummary": { "type": "string" },
        "registryPath": { "type": "string" },
        "riskFlags": { "type": "array", "items": { "type": "string" } }
      }
    },
    "nextAction": { "type": "string", "description": "确认后的下一步动作" }
  }
}
```

---

## 4. 阶段状态枚举速查

| 状态 | 可达的下一状态 | 触发条件 |
|------|-------------|---------|
| `pending` | `ready` | 前置阶段 `done` |
| `ready` | `running` | Claude 检测到前置产物就绪 |
| `running` | `done` | 产物就绪 + 门禁检查通过 |
| `running` | `failed` | 异常（模型全不可用 / 产物生成失败） |
| `running` | `degraded` | 部分模型不可用，降级执行 |
| `done` | (next).`ready` | 自动推进 |
| `awaiting_user` | `running` | 用户 confirm / modify |
| `awaiting_user` | `pending`(prev) | 用户 reject |
| `failed` | `ready` | 手动 retry |
| `skipped` | (next).`ready` | 跳过，直接推进 |
| `degraded` | (next).`ready` | 降级推进 |

---

## 5. 门禁检查清单

### G1 门禁（ARR → 方案生成）

```json
{
  "checks": [
    { "name": "prd_exists", "description": "PRD 文件存在于 docs/prd/" },
    { "name": "arr_registry_exists", "description": "ARR Registry 文件存在" },
    { "name": "no_open_defects", "description": "无 status=confirmed 的 🔴 requirement_defect" }
  ]
}
```

### G2 门禁（ADR → 开发）

```json
{
  "checks": [
    { "name": "design_exists", "description": "设计文档存在于 docs/plans/" },
    { "name": "adr_registry_exists", "description": "ADR Registry 文件存在" },
    { "name": "no_open_defects", "description": "无 status=confirmed 的 🔴 design_defect" }
  ]
}
```

### G3 门禁（开发 → 合入）

```json
{
  "checks": [
    { "name": "cr_converged", "description": "CR 收敛：本轮无新 P0/P1" },
    { "name": "all_p0_fixed", "description": "所有 P0 已修复 + 验收通过" },
    { "name": "all_p1_resolved", "description": "所有 P1 已修复 或 确认降级" },
    { "name": "tests_pass", "description": "全部测试通过" },
    { "name": "lint_pass", "description": "Lint 通过" },
    { "name": "tr_registry_exists", "description": "TR Registry 存在（Stage 6 已实施时）" }
  ]
}
```

---

## 6. Tier 豁免矩阵

| 阶段 | Tier 1 | Tier 2 | Tier 3 |
|------|:------:|:------:|:------:|
| STAGE_0_RR_GENERATE | skip | ✅ | ✅ |
| STAGE_1_ARR_REVIEW | skip | ✅ | ✅ |
| STAGE_G1_CONFIRM | skip | ✅ | ✅ |
| STAGE_2_DR_GENERATE | skip | ✅ | ✅ |
| STAGE_3_ADR_REVIEW | skip | ✅ | ✅ |
| STAGE_G2_CONFIRM | skip | ✅ | ✅ |
| STAGE_4_DEV | ✅ | ✅ | ✅ |
| STAGE_5_CR_REVIEW | skip‡ | ✅ | ✅ |
| STAGE_6_TR_REVIEW | skip | skip† | skip† |
| STAGE_G3_CONFIRM | skip | ✅ | ✅ |

> † 待 Phase 4 实现后启用  
> ‡ Tier 1 可跳过 CR，但标记 `⚠️ 未经过对抗式CR`，禁止合入 main

---

## 7. PipelinePlan Schema（智能入口输出）

`/pipeline:go` 分析完成后输出的计划结构：

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["module", "tier", "taskType", "complexity", "domain", "riskLevel", "startAt", "stages"],
  "properties": {
    "module": { "type": "string" },
    "tier": { "enum": ["Tier1", "Tier2", "Tier3"] },
    "taskType": { "enum": ["feature", "bugfix", "refactor", "config", "exploration"] },
    "complexity": { "enum": ["simple", "medium", "complex"] },
    "domain": { "enum": ["frontend", "backend", "fullstack"] },
    "riskLevel": { "enum": ["low", "medium", "high", "critical"] },
    "startAt": { "type": "string", "description": "起始阶段枚举值" },
    "estimatedDuration": { "type": "string", "description": "如 '30-60 min'" },
    "generatedAt": { "type": "string", "format": "date-time" },
    "stages": {
      "type": "array",
      "items": {
        "type": "object",
        "required": ["stage", "status", "reason"],
        "properties": {
          "stage": { "type": "string" },
          "status": { "enum": ["skipped", "pending"] },
          "reason": { "type": "string" }
        }
      }
    },
    "artifacts": {
      "type": "object",
      "properties": {
        "existing": { "type": "array", "items": { "type": "string" } },
        "toCreate": { "type": "array", "items": { "type": "string" } }
      }
    },
    "warnings": { "type": "array", "items": { "type": "string" } }
  }
}
```

---

## 8. DevRouting Schema（DEV 阶段路由记录）

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "properties": {
    "detectedDomain": { "enum": ["frontend", "backend", "fullstack", "config"] },
    "primaryModel": { "type": "string" },
    "supervisorModel": { "type": "string", "default": "Claude" },
    "rationale": { "type": "string" },
    "filesByDomain": {
      "type": "object",
      "properties": {
        "frontend": { "type": "array", "items": { "type": "string" } },
        "backend": { "type": "array", "items": { "type": "string" } }
      }
    },
    "parallelMode": { "type": "boolean", "default": false },
    "safetyOverride": { "type": "boolean", "default": false },
    "safetyOverrideReason": { "type": ["string", "null"] },
    "integrationIssues": { "type": "integer", "default": 0 },
    "integrationRetries": { "type": "integer", "default": 0, "maximum": 2 },
    "integrationResult": { "enum": ["PASS", "FIXED", "MANUAL", null] }
  }
}
```

---

## 9. 新增阶段状态（v2 扩展）

在原有 8 个状态值（pending/ready/running/awaiting_user/done/skipped/failed/degraded）基础上新增：

| 状态 | 含义 | 触发 |
|------|------|------|
| `superseded` | 阶段被 back 或 jump 回退，产物已归档 | back / jump-to(backward) |
| `cancelled` | 阶段在运行中被 cancel | cancel |
| `jumped` | 阶段被 jump-to 向前跳过 | jump-to(forward) |

### 扩展状态转移表

| 操作 | 当前阶段状态变更 | 归档 |
|------|---------------|------|
| back | done/running → superseded | 当前阶段产物归档 |
| cancel | running/awaiting_user → cancelled | 不归档（保留原位） |
| jump-to(forward) | 中间阶段 → jumped | 未生成产物的不归档；已生成（done）的不标记 |
| jump-to(backward) | 同 back → superseded | 同 back |

---

## 10. 流水线状态机操作速查

| 命令 | 前提 | 目标 | 约束 |
|------|------|------|------|
| `/pipeline back` | pipelineStatus=active, currentStage≠IDLE | 上一非跳过阶段 | CR_FIX_LOOP→CR_REVIEW, G1→ARR, G2→ADR, G3→CR |
| `/pipeline cancel` | 无 | 取消运行 | 产物保留，可恢复 |
| `/pipeline jump-to <S>` | S 有效且 S≠DONE | S | 中间阶段归档 |

详见 `.claude/rules/pipeline-state-machine.md`
