#!/usr/bin/env bash
# diagnose_skill.sh — Check OpenClaw config for common skill-breaking issues.
# Usage: bash diagnose_skill.sh [skill_name]
# Runs on the user's OpenClaw host machine (ThinkPad, Mac, etc.)

set -euo pipefail
SKILL="${1:-}"
CONFIG="$HOME/.openclaw/openclaw.json"

echo "=== OpenClaw Skill Diagnostic ==="
echo ""

# 1. Check config file exists
if [[ ! -f "$CONFIG" ]]; then
  echo "[FAIL] $CONFIG not found."
  exit 1
fi
echo "[OK] Config file exists: $CONFIG"

# 2. Check tools section
if python3 -c "import json; c=json.load(open('$CONFIG')); assert 'tools' in c" 2>/dev/null; then
  echo "[OK] 'tools' section present"
else
  echo "[FAIL] 'tools' section MISSING — agent cannot run exec commands."
  echo "  FIX: Add tools.profile, tools.allow, and tools.exec to openclaw.json"
fi

# 3. Check exec.host
if python3 -c "
import json; c=json.load(open('$CONFIG'))
host = c.get('tools',{}).get('exec',{}).get('host','')
assert host == 'gateway'
" 2>/dev/null; then
  echo "[OK] tools.exec.host = 'gateway'"
else
  echo "[WARN] tools.exec.host is NOT 'gateway' — exec may try to use a sandbox."
  echo "  FIX: Set tools.exec.host to 'gateway' in openclaw.json"
fi

# 4. Check exec.ask
if python3 -c "
import json; c=json.load(open('$CONFIG'))
ask = c.get('tools',{}).get('exec',{}).get('ask','')
assert ask == 'off'
" 2>/dev/null; then
  echo "[OK] tools.exec.ask = 'off'"
else
  echo "[WARN] tools.exec.ask is NOT 'off' — agent may hang waiting for approval."
  echo "  FIX: Set tools.exec.ask to 'off' for headless/Telegram use"
fi

# 5. Check skill registration
if [[ -n "$SKILL" ]]; then
  if python3 -c "
import json; c=json.load(open('$CONFIG'))
assert '$SKILL' in c.get('skills',{}).get('entries',{})
" 2>/dev/null; then
    echo "[OK] Skill '$SKILL' registered in skills.entries"
  else
    echo "[FAIL] Skill '$SKILL' NOT registered in skills.entries"
    echo "  FIX: Add skills.entries.$SKILL with env vars to openclaw.json"
  fi

  # Check skill env var
  ENV_VAR=$(python3 -c "
import json; c=json.load(open('$CONFIG'))
env = c.get('skills',{}).get('entries',{}).get('$SKILL',{}).get('env',{})
for k in env: print(k)
" 2>/dev/null || true)
  if [[ -n "$ENV_VAR" ]]; then
    echo "[OK] Skill '$SKILL' has env vars: $ENV_VAR"
  else
    echo "[WARN] Skill '$SKILL' has no env vars configured"
  fi

  # Check skill directory exists
  SKILL_DIR="$HOME/.openclaw/workspace/skills/$SKILL"
  if [[ -d "$SKILL_DIR" ]]; then
    echo "[OK] Skill directory exists: $SKILL_DIR"
    if [[ -f "$SKILL_DIR/SKILL.md" ]]; then
      echo "[OK] SKILL.md found"
    else
      echo "[FAIL] SKILL.md not found in $SKILL_DIR"
    fi
  else
    echo "[WARN] Skill directory not found at $SKILL_DIR"
    echo "  The skill may be installed elsewhere or via ClawHub"
  fi
fi

# 6. Check systemd environment (Linux only)
if command -v systemctl &>/dev/null; then
  if [[ -n "$SKILL" && -n "$ENV_VAR" ]]; then
    FIRST_VAR=$(echo "$ENV_VAR" | head -1)
    if systemctl --user show-environment 2>/dev/null | grep -q "$FIRST_VAR"; then
      echo "[OK] $FIRST_VAR visible in systemd user environment"
    else
      echo "[WARN] $FIRST_VAR NOT in systemd user environment"
      echo "  FIX: Run 'systemctl --user import-environment $FIRST_VAR'"
    fi
  fi
fi

# 7. Check gateway is running
if systemctl --user is-active openclaw-gateway.service &>/dev/null; then
  echo "[OK] openclaw-gateway.service is active"
else
  echo "[WARN] openclaw-gateway.service is NOT active"
  echo "  FIX: Run 'systemctl --user start openclaw-gateway.service'"
fi

echo ""
echo "=== Diagnostic complete ==="
