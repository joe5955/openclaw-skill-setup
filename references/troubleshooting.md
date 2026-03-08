# Troubleshooting Guide

## Table of Contents

1. Common Symptoms and Root Causes
2. Exec Tool Issues
3. Skill Registration Issues
4. Environment Variable Issues
5. Gateway and Systemd Issues

---

## 1. Common Symptoms and Root Causes

| Symptom | Likely Cause | Fix |
|---------|-------------|-----|
| Agent says "authentication token not provided" | Skill env var not registered in `openclaw.json` | Add skill to `skills.entries` with `env` block |
| Agent returns "page-not-found" error | Agent hallucinating instead of running curl | Enable exec tool (add `tools` section) |
| Agent returns "Total Found: 0" | Agent faking results, not using exec | Enable exec tool with `host: "gateway"` |
| Agent hangs or times out on commands | `tools.exec.ask` not set to `"off"` | Set `tools.exec.ask: "off"` |
| Docker containers spawn unexpectedly | `exec.host` defaulting to `"sandbox"` | Explicitly set `tools.exec.host: "gateway"` |
| Agent says it can't run commands | `tools` section missing or `profile` not `"full"` | Add full tools section |
| Config changes not taking effect | Gateway not restarted | Run `systemctl --user restart openclaw-gateway.service` |

## 2. Exec Tool Issues

The exec tool allows the agent to run shell commands. Most ClawHub skills depend on exec to call APIs via curl.

**Required config** (in `openclaw.json`):

```json
"tools": {
    "profile": "full",
    "allow": ["*"],
    "exec": {
        "host": "gateway",
        "security": "full",
        "ask": "off"
    }
}
```

**Key settings:**

- `host: "gateway"` — Run commands on the host machine, not in a Docker sandbox. Without this, exec defaults to `"sandbox"` even if no sandbox is configured (GitHub Issue #4689).
- `security: "full"` — Allow all commands without restrictions. Required for curl, git, npm, etc.
- `ask: "off"` — Do not prompt for approval before running commands. Critical for headless/Telegram use where there is no UI to click "approve."

**Security note:** With these settings, the agent can run any command on the host. Only use on trusted personal machines.

## 3. Skill Registration Issues

Skills must be registered in `openclaw.json` under `skills.entries` to inject environment variables.

```json
"skills": {
    "entries": {
        "skill-name": {
            "env": {
                "API_TOKEN": "your-token-here"
            }
        }
    }
}
```

**Verification steps:**

1. Check skill directory exists: `ls ~/.openclaw/workspace/skills/<skill-name>/SKILL.md`
2. Check registration: `python3 -c "import json; c=json.load(open('$HOME/.openclaw/openclaw.json')); print(json.dumps(c.get('skills',{}).get('entries',{}), indent=2))"`
3. Check gateway detected it: `journalctl --user -u openclaw-gateway.service -n 50 --no-pager | grep -i skill`

## 4. Environment Variable Issues

On Linux with systemd, the gateway service does NOT inherit shell environment variables from `~/.bashrc`.

**Three ways to pass env vars to the gateway:**

1. **skills.entries.env** (recommended) — Declare in `openclaw.json` per skill
2. **systemd environment file** — Create `~/.config/environment.d/myvar.conf` with `KEY=value`, then `systemctl --user import-environment KEY`
3. **systemd override** — `systemctl --user edit openclaw-gateway.service` and add `Environment=KEY=value`

After any change: `systemctl --user restart openclaw-gateway.service`

**Verify env is visible to gateway:**
```bash
systemctl --user show-environment | grep MY_VAR
```

## 5. Gateway and Systemd Issues

**Check gateway status:**
```bash
systemctl --user status openclaw-gateway.service
```

**View recent logs:**
```bash
journalctl --user -u openclaw-gateway.service -n 100 --no-pager
```

**Restart gateway:**
```bash
systemctl --user restart openclaw-gateway.service
# or: openclaw gateway restart
```

**Check for config reload events:**
```bash
journalctl --user -u openclaw-gateway.service --no-pager | grep "config change"
```
