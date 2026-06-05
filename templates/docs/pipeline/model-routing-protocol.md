# 模型路由协议

> 本文档是 `.claude/rules/model-routing.md` 的补充协议，包含完整检测算法、并行编排、集成验证规范。
> DEV 阶段开始时按需读取。

---

## 1. 完整文件分类算法

### 1.1 输入

```typescript
interface ClassificationInput {
  files: string[];           // git diff --name-only 输出
  repoRoot: string;          // /Users/txs/Desktop/2026award
}
```

### 1.2 分类流程

```
Step 1: 获取变更文件列表
  git diff --name-only {baseRef}...HEAD

Step 2: 逐文件分类
  对每个文件：
    if isFrontendFile(file) → frontendFiles.push(file)
    else if isBackendFile(file) → backendFiles.push(file)
    else → backendFiles.push(file)  // 保守默认

Step 3: 领域判定
  if frontendFiles.length > 0 AND backendFiles.length == 0 → "frontend"
  if backendFiles.length > 0 AND frontendFiles.length == 0 → "backend"
  if both > 0 → "fullstack"

Step 4: 输出分类结果
  {
    domain: "frontend|backend|fullstack",
    frontendFiles: [...],
    backendFiles: [...],
    frontendCount: N,
    backendCount: M
  }
```

### 1.3 isFrontendFile 详细规则

```
function isFrontendFile(filepath: string): boolean {
  // 1. 路径匹配
  if (filepath.startsWith("frontend/src/")) return true;
  if (filepath.startsWith("frontend/")) {
    // 排除纯配置
    if (filepath.endsWith("package.json")) return false;
    if (filepath.endsWith("tsconfig.json")) return false;
    return true;
  }

  // 2. 扩展名匹配
  const ext = path.extname(filepath);
  if ([".tsx", ".jsx", ".css", ".scss", ".less"].includes(ext)) return true;

  // 3. 目录名匹配（在 frontend 上下文外也尝试）
  if (filepath.includes("/components/") && ext === ".tsx") return true;
  if (filepath.includes("/pages/") && ext === ".tsx") return true;

  // 4. 内容匹配（如需：Read 文件内容检测 import）
  // 不在分类阶段执行，太慢。仅用于模糊文件的二次确认。

  return false;
}
```

### 1.4 isBackendFile 详细规则

```
function isBackendFile(filepath: string): boolean {
  // 1. 路径匹配
  if (filepath.startsWith("backend/src/")) return true;
  if (filepath.startsWith("backend/")) {
    if (filepath.endsWith("package.json")) return true;  // 依赖变更影响后端
    return true;
  }

  // 2. 扩展名匹配
  const ext = path.extname(filepath);
  if (ext === ".ts" && !filepath.endsWith(".tsx")) {
    // .ts 文件默认归后端（除非明确在 frontend 目录）
    if (!filepath.includes("frontend")) return true;
  }

  // 3. 特殊文件
  if (filepath.includes("prisma/schema.prisma")) return true;
  if (filepath.includes("docker-compose")) return true;
  if (filepath.includes("Dockerfile")) return true;

  // 4. 基础设施
  if (filepath === "package.json" && !filepath.includes("frontend")) return true;

  return false;
}
```

---

## 2. 前后端契约文件处理

### 2.1 shared types

```
若变更涉及 shared types（如 frontend/src/types/ 和 backend/src/types/ 同步变更）：
  → 判定为 fullstack（即使只有 types 文件变更）
  → 路由：Claude 单独处理（类型契约需一致，不适合分给两个模型）
```

### 2.2 API 契约文件

```
若变更仅涉及 API 类型定义文件（如 openapi schema、generated types）：
  → 判定为 backend（API 契约通常由后端驱动）
  → 路由到 Codex，Claude 审核
```

---

## 3. 并行编排详细流程

### 3.1 任务拆分

```
fullstack 模式下的任务生成：

Claude 分析设计文档和 git diff 后，为每个代理生成独立任务：

Gemini 任务模板：
  "实现前端变更：
   模块：{module}
   设计文档：docs/plans/{module}.md
   变更文件：{frontendFiles}
   
   要求：
   1. 遵循项目前端规范（Vite + React + TypeScript）
   2. TDD：先写测试（RED），再实现（GREEN）
   3. 后端 API 契约以设计文档 §4 为准，不要自行修改
   4. 如有需要新的 API 端点，先标记 TODO，不要自行创建后端代码
   5. 完成后输出：修改摘要、测试结果、AC 自检"

Codex 任务模板：
  "实现后端变更：
   模块：{module}
   设计文档：docs/plans/{module}.md
   变更文件：{backendFiles}
   
   要求：
   1. 遵循项目后端规范（Express + Prisma + TypeScript）
   2. TDD：先写测试（RED），再实现（GREEN）
   3. API 契约严格对齐设计文档 §4
   4. 数据库变更有 migration 脚本
   5. 完成后输出：修改摘要、测试结果、AC 自检"
```

### 3.2 代理启动

```
并行启动两个代理：

const geminiTask = delegate_to_agent(
  agent_type: "gemini",
  task: geminiTaskPrompt,
  working_dir: "{repoRoot}"
);

const codexTask = delegate_to_agent(
  agent_type: "codex",
  task: codexTaskPrompt,
  working_dir: "{repoRoot}"
);

// 使用标准子代理等待协议（见 codex-delegate-rule.md）
// 活体检测，不设死线
```

---

## 4. 集成验证详细规范

### 4.1 API 契约对齐检查

```
两个代理都完成后，Claude 检查：

1. 提取前端代码中的 API 调用：
   rg "fetch\(|axios\.|api\.(get|post|put|delete)" frontend/src/ --no-filename
   → 解析出 {method, path, requestBody?, responseType?}

2. 提取后端代码中的路由定义：
   rg "router\.(get|post|put|delete)\(|app\.(get|post|put|delete)\(" backend/src/ --no-filename
   → 解析出 {method, path, handler}

3. 对比：
   - 前端调用 path 是否在后端路由中匹配？
   - HTTP method 是否一致？
   - 路径参数是否一致？

4. 输出对齐报告：
   契约对齐：✅ 全部匹配 / ⚠️ {N} 处不匹配
```

### 4.2 类型一致性检查

```
若项目有共享类型定义：

1. 提取前端使用的 API 类型：
   rg "interface|type" frontend/src/types/ --no-filename

2. 提取后端使用的 API 类型：
   rg "interface|type" backend/src/types/ --no-filename

3. 对比字段名、类型、可选性

4. 输出类型一致性报告
```

### 4.3 测试验证

```
1. 运行前端测试：
   cd frontend && npx vitest run

2. 运行后端测试：
   cd backend && npx tsx --test --test-concurrency=1

3. 运行集成测试（如有）

4. 全绿 → 集成验证 PASS
   有失败 → 分析失败归属 → 委派对应代理修复
```

---

## 5. 路由决策记录

DEV 阶段完成后，在 state 文件记录：

```json
{
  "artifacts": {
    "devRouting": {
      "detectedDomain": "frontend|backend|fullstack|config",
      "primaryModel": "Gemini|Codex|Claude|Gemini+Codex",
      "supervisorModel": "Claude",
      "rationale": "检测到 {N} 个前端文件 + {M} 个后端文件",
      "filesByDomain": {
        "frontend": ["..."],
        "backend": ["..."]
      },
      "parallelMode": true|false,
      "safetyOverride": false,
      "safetyOverrideReason": null,
      "integrationIssues": 0,
      "integrationRetries": 0,
      "integrationResult": "PASS|FIXED|MANUAL"
    }
  }
}
```

---

## 6. 边界场景处理

### 6.1 仅测试文件变更

```
若 git diff 仅涉及测试文件（*.test.ts, *.test.tsx, *.spec.ts）：
  → 判定为对应领域（前端测试 → frontend，后端测试 → backend）
  → 路由到 Gemini（前端测试）或 Codex（后端测试）
```

### 6.2 仅文档/配置变更

```
若 git diff 仅涉及 .md / .json 配置文件（非 package.json）：
  → 判定为 config
  → Claude 单独处理
```

### 6.3 大型重构（>20 文件）

```
若变更文件 > 20：
  → 不适用简单路由
  → Claude 需要先做重构规划：
    1. 分析重构影响范围
    2. 制定分步重构计划
    3. 按依赖顺序逐步委派代理
  → devRouting.safetyOverride = true
  → devRouting.safetyOverrideReason = "大规模重构，需要 Claude 主导分步执行"
```

### 6.4 数据库迁移

```
若 git diff 涉及 prisma/schema.prisma 或 prisma/migrations/：
  → 额外标记 "含数据库迁移"
  → devRouting 追加 migrationInfo
  → 强制 Claude 审核迁移脚本（即使路由到 Codex）
```
