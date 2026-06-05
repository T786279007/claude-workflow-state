#!/usr/bin/env bash
# ╔══════════════════════════════════════════════════════════════╗
# ║  Claude Workflow State — Universal Installer                ║
# ║                                                            ║
# ║  Installs:                                                 ║
# ║    • Global hooks: workflow state tracking + loop detection ║
# ║    • Project rules: ARR/ADR/CR adversarial review system   ║
# ║    • Project templates: pipeline state, schemas, protocols ║
# ╚══════════════════════════════════════════════════════════════╝
#
# Usage:
#   bash install.sh                  # Full install (recommended)
#   bash install.sh --hooks-only     # Global hooks only
#   bash install.sh --project-only   # Project rules+templates only
#
# Quick install from GitHub:
#   curl -fsSL https://raw.githubusercontent.com/T786279007/claude-workflow-state/main/install.sh | bash

set -euo pipefail

CLAUDE_DIR="${HOME}/.claude"
SCRIPTS_DIR="${CLAUDE_DIR}/scripts"
HOOKS_DIR="${SCRIPTS_DIR}/hooks"
LIB_DIR="${SCRIPTS_DIR}/lib"
HOOKS_JSON="${CLAUDE_DIR}/hooks/hooks.json"
STATE_DIR="${CLAUDE_DIR}/state/workflow"

# Resolve source directory
if [[ -f "${BASH_SOURCE[0]}" ]]; then
  SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
else
  SOURCE_DIR="$(pwd)"
fi

# Colors
RED='\033[0;31m'; GREEN='\033[0;32m'; BLUE='\033[0;34m'
YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
BOLD='\033[1m'

# ── Parse args ──────────────────────────────

MODE="full"
for arg in "$@"; do
  case "$arg" in
    --hooks-only)   MODE="hooks" ;;
    --project-only) MODE="project" ;;
    --full)         MODE="full" ;;
    --help|-h)
      echo "Usage: bash install.sh [--hooks-only|--project-only|--full]"
      echo "  (no flag)    Full install: global hooks + project rules"
      echo "  --hooks-only Global hooks only (workflow state tracking)"
      echo "  --project-only Project rules + templates only"
      exit 0 ;;
  esac
done

echo -e "${BLUE}╔══════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║   Claude Workflow State — Installer         ║${NC}"
echo -e "${BLUE}╚══════════════════════════════════════════════╝${NC}"
echo ""
echo -e "  Mode: ${CYAN}${MODE}${NC}"
echo ""

# ── Prerequisites ───────────────────────────

if ! command -v node &>/dev/null; then
  echo -e "${RED}Error: Node.js is required but not found.${NC}"
  exit 1
fi

# ── Create directories ──────────────────────

mkdir -p "${HOOKS_DIR}" "${LIB_DIR}" "${STATE_DIR}/turns"

# ═══════════════════════════════════════════════
#  PART 1: Global Hooks
# ═══════════════════════════════════════════════

if [[ "$MODE" == "full" || "$MODE" == "hooks" ]]; then

echo -e "${BOLD}━━━ Part 1: Global Hooks ━━━${NC}"
echo ""

# 1a. Copy hook scripts
HOOK_FILES=("workflow-state.js" "workflow-resume.js")
for hook in "${HOOK_FILES[@]}"; do
  src="${SOURCE_DIR}/hooks/${hook}"
  dst="${HOOKS_DIR}/${hook}"
  if [[ -f "$src" ]]; then
    cp "$src" "$dst"; chmod +x "$dst"
    echo -e "  ${GREEN}✓${NC} ${hook} → hooks/"
  else
    echo -e "  ${RED}✗${NC} ${hook} not found"
  fi
done

# 1b. Copy shared lib
lib_src="${SOURCE_DIR}/lib/workflow-detector.js"
lib_dst="${LIB_DIR}/workflow-detector.js"
if [[ -f "$lib_src" ]]; then
  cp "$lib_src" "$lib_dst"
  echo -e "  ${GREEN}✓${NC} workflow-detector.js → lib/"
fi

# 1c. Validate
echo ""
echo -e "${BOLD}  Validating...${NC}"
ALL_OK=true
for f in "${HOOKS_DIR}/workflow-state.js" "${HOOKS_DIR}/workflow-resume.js" "${LIB_DIR}/workflow-detector.js"; do
  if node -c "$f" 2>/dev/null; then
    echo -e "  ${GREEN}✓${NC} $(basename $f) OK"
  else
    echo -e "  ${RED}✗${NC} $(basename $f) SYNTAX ERROR"
    ALL_OK=false
  fi
done
[[ "$ALL_OK" != "true" ]] && { echo -e "${RED}Syntax check failed.${NC}"; exit 1; }

# 1d. Register hooks
echo ""
echo -e "${BOLD}  Registering hooks...${NC}"

if [[ -f "$HOOKS_JSON" ]]; then
  BACKUP="${HOOKS_JSON}.backup-$(date +%Y%m%d-%H%M%S)"
  cp "$HOOKS_JSON" "$BACKUP"

  node --input-type=module -e "
  import { readFileSync, writeFileSync } from 'fs';
  import { homedir } from 'os';
  const home = homedir();
  const hooksJson = JSON.parse(readFileSync('${HOOKS_JSON}', 'utf-8'));
  const hooks = hooksJson.hooks || {};

  const registrations = [
    {
      event: 'UserPromptSubmit',
      hookId: 'prompt:workflow-state',
      script: 'scripts/hooks/workflow-state.js',
      desc: 'Inject workflow state breadcrumb on every user prompt with loop detection',
      timeout: 3
    },
    {
      event: 'SessionStart',
      hookId: 'session:workflow-resume',
      script: 'scripts/hooks/workflow-resume.js',
      desc: 'Restore workflow pipeline/task state on session start, clear, or compact',
      timeout: 5
    }
  ];

  for (const reg of registrations) {
    if (!hooks[reg.event]) hooks[reg.event] = [];
    const already = hooks[reg.event].some(e =>
      e.hooks && e.hooks.some(h => h.command && h.command.includes(reg.hookId))
    );
    if (already) {
      console.log('  ⏭  ' + reg.event + ' (already registered)');
      continue;
    }
    hooks[reg.event].push({
      matcher: '*',
      hooks: [{
        type: 'command',
        command: 'node \"' + home + '/.claude/' + reg.script + '\" \"' + reg.hookId + '\" \"' + reg.script + '\" \"standard,strict\"',
        timeout: reg.timeout
      }],
      description: reg.desc
    });
    console.log('  ✓ ' + reg.event + ' → ' + reg.hookId);
  }
  hooksJson.hooks = hooks;
  writeFileSync('${HOOKS_JSON}', JSON.stringify(hooksJson, null, 2) + '\n', 'utf-8');
  console.log('  ✓ hooks.json updated (backup: ' + '${BACKUP}' + ')');
  "
else
  # Create fresh hooks.json
  node --input-type=module -e "
  import { writeFileSync } from 'fs';
  import { homedir } from 'os';
  const home = homedir();
  const hooksJson = {
    '\$schema': 'https://json.schemastore.org/claude-code-settings.json',
    hooks: {
      UserPromptSubmit: [{
        matcher: '*',
        hooks: [{
          type: 'command',
          command: 'node \"' + home + '/.claude/scripts/hooks/workflow-state.js\"',
          timeout: 3
        }],
        description: 'Inject workflow state breadcrumb'
      }],
      SessionStart: [{
        matcher: '*',
        hooks: [{
          type: 'command',
          command: 'node \"' + home + '/.claude/scripts/hooks/workflow-resume.js\"',
          timeout: 5
        }],
        description: 'Restore workflow state on session start'
      }]
    }
  };
  writeFileSync('${HOOKS_JSON}', JSON.stringify(hooksJson, null, 2) + '\n', 'utf-8');
  console.log('  ✓ Created hooks.json');
  "
fi

echo ""
echo -e "  ${GREEN}Global hooks installed.${NC}"
echo -e "  ${YELLOW}⚠ Restart Claude Code to activate.${NC}"

fi  # end hooks section

# ═══════════════════════════════════════════════
#  PART 2: Project Rules + Templates
# ═══════════════════════════════════════════════

if [[ "$MODE" == "full" || "$MODE" == "project" ]]; then

echo ""
echo -e "${BOLD}━━━ Part 2: Project Rules & Templates ━━━${NC}"
echo ""

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"

if [[ ! -d "$PROJECT_DIR/.git" ]] && [[ ! -f "$PROJECT_DIR/package.json" ]]; then
  echo -e "  ${YELLOW}⚠ No project detected at: ${PROJECT_DIR}${NC}"
  echo -e "  ${YELLOW}  Run from a project root, or use --project-only with CLAUDE_PROJECT_DIR set.${NC}"
  echo -e "  ${YELLOW}  Skipping project-level installation.${NC}"
else
  echo -e "  Project: ${CYAN}${PROJECT_DIR}${NC}"
  echo ""

  # 2a. Install rules
  RULES_SRC="${SOURCE_DIR}/rules"
  RULES_DST="${PROJECT_DIR}/.claude/rules"
  mkdir -p "$RULES_DST"

  echo -e "  ${BOLD}Rules → .claude/rules/${NC}"
  RULES_COUNT=0
  for rule in "$RULES_SRC"/*.md; do
    name=$(basename "$rule")
    dst="${RULES_DST}/${name}"
    if [[ -f "$dst" ]]; then
      echo -e "    ${YELLOW}⏭${NC}  ${name} (exists, skipped)"
    else
      cp "$rule" "$dst"
      echo -e "    ${GREEN}✓${NC}  ${name}"
      ((RULES_COUNT++))
    fi
  done
  echo -e "  ${GREEN}${RULES_COUNT} rules installed${NC}"

  # 2b. Install docs templates
  DOCS_SRC="${SOURCE_DIR}/templates/docs"
  DOCS_DST="${PROJECT_DIR}/docs"
  mkdir -p "$DOCS_DST"

  echo ""
  echo -e "  ${BOLD}Templates → docs/${NC}"

  # Function to recursively copy templates
  copy_templates() {
    local src="$1" dst="$2" prefix="$3"
    for item in "$src"/*; do
      local name=$(basename "$item")
      local rel="${prefix}${name}"
      if [[ -d "$item" ]]; then
        mkdir -p "${dst}/${name}"
        copy_templates "$item" "${dst}/${name}" "${rel}/"
      elif [[ -f "$item" ]]; then
        local target="${dst}/${name}"
        if [[ -f "$target" ]]; then
          echo -e "    ${YELLOW}⏭${NC}  ${rel} (exists)"
        else
          cp "$item" "$target"
          echo -e "    ${GREEN}✓${NC}  ${rel}"
        fi
      fi
    done
  }

  TEMPLATES_COUNT=0
  copy_templates "$DOCS_SRC" "$DOCS_DST" "" | while read line; do
    echo "$line"
    if echo "$line" | grep -q "✓"; then ((TEMPLATES_COUNT++)); fi
  done

  # 2c. Install CLAUDE.md template (only if no existing CLAUDE.md)
  CLAUDE_TEMPLATE="${SOURCE_DIR}/templates/CLAUDE.md"
  CLAUDE_DST="${PROJECT_DIR}/CLAUDE.md"
  if [[ -f "$CLAUDE_TEMPLATE" ]]; then
    if [[ -f "$CLAUDE_DST" ]]; then
      echo -e "    ${YELLOW}⏭${NC}  CLAUDE.md (exists, skipped)"
    else
      cp "$CLAUDE_TEMPLATE" "$CLAUDE_DST"
      echo -e "    ${GREEN}✓${NC}  CLAUDE.md"
    fi
  fi

  echo ""
  echo -e "  ${GREEN}Project templates installed.${NC}"

  # Summary of what was installed
  echo ""
  echo -e "  ${BOLD}Installed structure:${NC}"
  echo -e "    .claude/rules/"
  for f in "$RULES_DST"/*.md; do
    echo -e "      ├── $(basename $f)"
  done
  echo -e "    docs/"
  echo -e "      ├── cr/      (schemas, prompts, output guides)"
  echo -e "      ├── adr/     (schemas, prompts, output guides)"
  echo -e "      ├── arr/     (schemas, prompts, output guides)"
  echo -e "      └── pipeline/ (state template, protocols, schemas)"

fi

fi  # end project section

# ═══════════════════════════════════════════════
#  Done
# ═══════════════════════════════════════════════

echo ""
echo -e "${GREEN}╔══════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║   Installation Complete!                    ║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════════╝${NC}"
echo ""
echo -e "  ${BOLD}What's installed:${NC}"
if [[ "$MODE" == "full" || "$MODE" == "hooks" ]]; then
  echo -e "    ${CYAN}Global hooks${NC} — workflow state breadcrumbs + loop detection"
  echo -e "    ${CYAN}Session resume${NC} — auto-restore state after context compaction"
fi
if [[ "$MODE" == "full" || "$MODE" == "project" ]]; then
  echo -e "    ${CYAN}9 rules${NC} — ARR/ADR/CR adversarial review + pipeline orchestration"
  echo -e "    ${CYAN}24 templates${NC} — schemas, protocols, prompt templates, state files"
fi
echo ""
echo -e "  ${BOLD}Quick start:${NC}"
echo -e "    /pipeline:go \"describe your task\"   — smart entry point"
echo -e "    /对抗式CR                            — force 4-model code review"
echo ""
echo -e "  ${BOLD}Documentation:${NC}"
echo -e "    README.md in the installed rules + templates"
echo -e "    https://github.com/T786279007/claude-workflow-state"
echo ""
[[ "$MODE" == "full" || "$MODE" == "hooks" ]] && echo -e "  ${YELLOW}⚠ Restart Claude Code for hooks to take effect.${NC}"

