#!/usr/bin/env bash
# Claude Workflow State — Installer
# Installs global hooks that track workflow/pipeline state across all projects.
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/T786279007/claude-workflow-state/main/install.sh | bash
#   # or locally:
#   bash install.sh
#
# What it does:
#   1. Copies hook scripts to ~/.claude/scripts/hooks/
#   2. Copies shared lib to ~/.claude/scripts/lib/
#   3. Registers hooks in ~/.claude/hooks/hooks.json
#
# No dependencies beyond Node.js (which Claude Code already requires).

set -euo pipefail

CLAUDE_DIR="${HOME}/.claude"
SCRIPTS_DIR="${CLAUDE_DIR}/scripts"
HOOKS_DIR="${SCRIPTS_DIR}/hooks"
LIB_DIR="${SCRIPTS_DIR}/lib"
HOOKS_JSON="${CLAUDE_DIR}/hooks/hooks.json"
STATE_DIR="${CLAUDE_DIR}/state/workflow"

# Resolve source directory (where this script + hook files live)
if [[ -f "${BASH_SOURCE[0]}" ]]; then
  SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
else
  SOURCE_DIR="$(pwd)"
fi

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${BLUE}╔══════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║   Claude Workflow State — Installer     ║${NC}"
echo -e "${BLUE}╚══════════════════════════════════════════╝${NC}"
echo ""

# Check prerequisites
if ! command -v node &>/dev/null; then
  echo -e "${RED}Error: Node.js is required but not found.${NC}"
  exit 1
fi

NODE_VERSION=$(node -v | cut -d'v' -f2 | cut -d'.' -f1)
if [[ "$NODE_VERSION" -lt 18 ]]; then
  echo -e "${YELLOW}Warning: Node.js 18+ recommended (found v$(node -v))${NC}"
fi

# Create directories
mkdir -p "${HOOKS_DIR}" "${LIB_DIR}" "${STATE_DIR}/turns"

echo -e "${GREEN}✓${NC} Directories ready"

# ── 1. Copy hooks ────────────────────────────

echo ""
echo "Installing hooks..."

HOOK_FILES=("workflow-state.js" "workflow-resume.js")
INSTALLED_HOOKS=()

for hook in "${HOOK_FILES[@]}"; do
  src="${SOURCE_DIR}/hooks/${hook}"
  dst="${HOOKS_DIR}/${hook}"

  if [[ ! -f "$src" ]]; then
    echo -e "${RED}  ✗ ${hook} not found in ${SOURCE_DIR}/hooks/${NC}"
    continue
  fi

  cp "$src" "$dst"
  chmod +x "$dst"
  echo -e "${GREEN}  ✓${NC} ${hook} → ${dst}"
  INSTALLED_HOOKS+=("$hook")
done

# ── 2. Copy shared lib ───────────────────────

echo ""
echo "Installing shared library..."

LIB_FILE="workflow-detector.js"
lib_src="${SOURCE_DIR}/lib/${LIB_FILE}"
lib_dst="${LIB_DIR}/${LIB_FILE}"

if [[ -f "$lib_src" ]]; then
  cp "$lib_src" "$lib_dst"
  echo -e "${GREEN}  ✓${NC} ${LIB_FILE} → ${lib_dst}"
else
  echo -e "${RED}  ✗ ${LIB_FILE} not found${NC}"
fi

# Validate syntax
echo ""
echo "Validating..."

ALL_OK=true
for hook in "${INSTALLED_HOOKS[@]}"; do
  if node -c "${HOOKS_DIR}/${hook}" 2>/dev/null; then
    echo -e "${GREEN}  ✓${NC} ${hook} syntax OK"
  else
    echo -e "${RED}  ✗${NC} ${hook} syntax ERROR"
    ALL_OK=false
  fi
done

if node -c "${LIB_DIR}/${LIB_FILE}" 2>/dev/null; then
  echo -e "${GREEN}  ✓${NC} ${LIB_FILE} syntax OK"
else
  echo -e "${RED}  ✗${NC} ${LIB_FILE} syntax ERROR"
  ALL_OK=false
fi

if [[ "$ALL_OK" != "true" ]]; then
  echo -e "${RED}Syntax check failed. Installation aborted.${NC}"
  exit 1
fi

# ── 3. Register hooks in hooks.json ──────────

echo ""
echo "Registering hooks..."

HOOKS_TO_REGISTER=(
  'UserPromptSubmit|prompt:workflow-state|scripts/hooks/workflow-state.js|standard,strict|Inject workflow state breadcrumb on every user prompt with loop detection|3'
  'SessionStart|session:workflow-resume|scripts/hooks/workflow-resume.js|standard,strict|Restore workflow pipeline/task state on session start, clear, or compact|5'
)

if [[ -f "$HOOKS_JSON" ]]; then
  # Back up original
  BACKUP="${HOOKS_JSON}.backup-$(date +%Y%m%d-%H%M%S)"
  cp "$HOOKS_JSON" "$BACKUP"

  # Use Node.js to merge hooks (handles JSON properly)
  node -e "
  const fs = require('fs');
  const path = require('path');
  const hooksJson = JSON.parse(fs.readFileSync('${HOOKS_JSON}', 'utf-8'));
  const hooks = hooksJson.hooks || {};

  const toRegister = JSON.parse(process.argv[1]);

  for (const entry of toRegister) {
    const [eventName, hookId, scriptPath, profiles, desc, timeoutSec] = entry;

    if (!hooks[eventName]) hooks[eventName] = [];

    // Check if already registered
    const alreadyRegistered = hooks[eventName].some(matcherEntry =>
      matcherEntry.hooks &&
      matcherEntry.hooks.some(h => h.command && h.command.includes(hookId))
    );

    if (alreadyRegistered) {
      console.log('  ⏭  ' + eventName + ' → ' + hookId + ' (already registered, skipping)');
      continue;
    }

    hooks[eventName].push({
      matcher: '*',
      hooks: [{
        type: 'command',
        command: 'node \"' + path.join(process.env.HOME, '.claude', scriptPath) + '\" \"' + hookId + '\" \"' + scriptPath + '\" \"' + profiles + '\"',
        timeout: parseInt(timeoutSec)
      }],
      description: desc
    });

    console.log('  ✓ ' + eventName + ' → ' + hookId);
  }

  hooksJson.hooks = hooks;
  fs.writeFileSync('${HOOKS_JSON}', JSON.stringify(hooksJson, null, 2) + '\n', 'utf-8');
  " "$(node -e "console.log(JSON.stringify([$(IFS=';'; for item in "${HOOKS_TO_REGISTER[@]}"; do echo "[\"${item}\"],"; done | sed 's/,$//')]))" 2>/dev/null || echo '[]')"

  echo -e "${GREEN}  ✓${NC} hooks.json updated (backup: ${BACKUP})"
else
  echo -e "${YELLOW}  ⚠ hooks.json not found at ${HOOKS_JSON}${NC}"
  echo "  Creating new hooks.json with workflow-state hooks..."
  node -e "
  const fs = require('fs');
  const path = require('path');
  const home = process.env.HOME;
  const hooksJson = {
    '\$schema': 'https://json.schemastore.org/claude-code-settings.json',
    hooks: {
      UserPromptSubmit: [{
        matcher: '*',
        hooks: [{
          type: 'command',
          command: 'node \"' + path.join(home, '.claude', 'scripts/hooks/workflow-state.js') + '\" \"' + 'prompt:workflow-state' + '\" \"' + 'scripts/hooks/workflow-state.js' + '\" \"' + 'standard,strict' + '\"',
          timeout: 3
        }],
        description: 'Inject workflow state breadcrumb on every user prompt with loop detection'
      }],
      SessionStart: [{
        matcher: '*',
        hooks: [{
          type: 'command',
          command: 'node \"' + path.join(home, '.claude', 'scripts/hooks/workflow-resume.js') + '\" \"' + 'session:workflow-resume' + '\" \"' + 'scripts/hooks/workflow-resume.js' + '\" \"' + 'standard,strict' + '\"',
          timeout: 5
        }],
        description: 'Restore workflow state on session start, clear, or compact'
      }]
    }
  };
  fs.writeFileSync('${HOOKS_JSON}', JSON.stringify(hooksJson, null, 2) + '\n', 'utf-8');
  console.log('  ✓ Created new hooks.json');
  "
fi

# ── Done ─────────────────────────────────────

echo ""
echo -e "${GREEN}╔══════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║   Installation Complete!                ║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════╝${NC}"
echo ""
echo "  Installed files:"
echo "    ${HOOKS_DIR}/workflow-state.js"
echo "    ${HOOKS_DIR}/workflow-resume.js"
echo "    ${LIB_DIR}/workflow-detector.js"
echo ""
echo "  Hook events registered:"
echo "    UserPromptSubmit — workflow state breadcrumb"
echo "    SessionStart     — workflow resume on session start"
echo ""
echo "  Supported formats:"
echo "    • docs/pipeline/state-*.json  (2026award pipeline)"
echo "    • .ccg/tasks/*/task.json      (CCG Workflow)"
echo ""
echo -e "  ${YELLOW}⚠ Restart Claude Code for hooks to take effect.${NC}"
echo ""
