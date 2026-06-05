# 归档清单 JSON Schema

> 本文档是 `.claude/rules/pipeline-state-machine.md` 的附录。
> 用于 back / cancel / jump-to 操作时的产物归档记录。

---

## ArchiveManifest Schema

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["pipelineId", "module", "archivedAt", "reason", "archivedStages"],
  "properties": {
    "pipelineId": {
      "type": "string",
      "description": "原流水线 UUID"
    },
    "module": {
      "type": "string",
      "description": "模块名"
    },
    "archivedAt": {
      "type": "string",
      "format": "date-time",
      "description": "归档时间"
    },
    "reason": {
      "enum": ["back", "cancel", "jump_over", "superseded"],
      "description": "归档原因"
    },
    "archivedStages": {
      "type": "array",
      "items": { "type": "string" },
      "description": "被归档的阶段列表"
    },
    "artifactMappings": {
      "type": "object",
      "description": "产物原始路径→归档路径映射",
      "additionalProperties": {
        "type": "object",
        "properties": {
          "originalPath": { "type": "string" },
          "archivedAs": { "type": "string" },
          "artifactType": {
            "enum": ["prd", "arrRegistry", "design", "adrRegistry", "crRegistry", "fixPackage", "verdict", "report", "other"]
          }
        }
      }
    },
    "supersededBy": {
      "type": ["string", "null"],
      "description": "若因 superseded 而归档，记录新 pipelineId"
    },
    "notes": {
      "type": "string",
      "description": "归档备注"
    }
  }
}
```

---

## 归档目录结构示例

```
docs/pipeline/archive/
  └── a1b2c3d4-e5f6-7890-abcd-ef1234567890/
      ├── manifest.json
      ├── STAGE_2_DR_GENERATE/
      │   └── design-draft-backup.md
      ├── STAGE_3_ADR_REVIEW/
      │   └── registry-backup.json
      └── STAGE_5_CR_REVIEW/
          └── registry-backup.json
```

---

## 产物归档规则

| 产物类型 | 归档方式 | 说明 |
|---------|---------|------|
| PRD | 复制文件 | 原文件保留 |
| ARR Registry | 复制文件 + 在原 index.json 标记 | 防止索引混乱 |
| Design 文档 | 复制文件 | 原文件保留 |
| ADR Registry | 同 ARR | |
| CR Registry | 复制文件 + 在原 index.json 标记 | 此 Registry 不再代表最新状态 |
| FixPackage | 移动文件 | 修复包不再有效 |
| Verdict | 移动文件 | 验收结论不再有效 |
| Report | 复制文件 | 保留历史记录 |
