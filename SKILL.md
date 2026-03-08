---
name: openclaw-skill-setup
description: Set up and troubleshoot ClawHub skills on OpenClaw instances running on Linux (systemd). Use when a user needs to install a ClawHub skill, register it in openclaw.json, enable the exec tool, configure environment variables for the gateway service, or diagnose why an installed skill is not working (e.g., agent returns empty results, authentication errors, or cannot run shell commands).
---

# OpenClaw Skill Setup and Troubleshooting

Configure OpenClaw to properly use ClawHub skills that depend on shell commands (curl, wget, etc.) and API tokens. Most skill failures trace to a missing `tools` section or unregistered environment variables.

## Prerequisites

- OpenClaw installed and running as a systemd user service on Linux
- Gateway accessible via Telegram, WhatsApp, or another channel
- The skill directory present in `~/.openclaw/workspace/skills/<skill-name>/`

## Setup Workflow

Setting up a ClawHub skill involves these steps:

1. Enable the exec tool in `openclaw.json`
2. Register the skill with its environment variables
3. Pass env vars to the systemd gateway service
4. Restart the gateway
5. Verify the skill works

### Step 1: Enable the Exec Tool

Most ClawHub skills instruct the agent to run curl/wget commands via the exec tool. Without this config, the agent reads SKILL.md instructions but **cannot execute commands**, causing it to hallucinate or return empty results.

Run the bundled script on the user's OpenClaw host machine:

```bash
python3 scripts/fix_openclaw_config.py
```

This adds the required `tools` section to `~/.openclaw/openclaw.json`:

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

**Why each setting matters:**

- `host: "gateway"` — Without this, exec defaults to `"sandbox"` even when no sandbox is configured, causing silent failures.
- `security: "full"` — Allows curl, git, npm, and other commands.
- `ask: "off"` — Prevents the agent from hanging while waiting for approval that never comes (critical for Telegram/headless use).

### Step 2: Register the Skill and Env Vars

Use the same script with skill arguments:

```bash
python3 scripts/fix_openclaw_config.py --skill <skill-name> --env KEY=VALUE
```

Example for the Apify skill:

```bash
python3 scripts/fix_openclaw_config.py --skill apify --env APIFY_TOKEN=apify_api_xxxxx
```

This adds the skill entry to `openclaw.json`:

```json
"skills": {
    "entries": {
        "apify": {
            "env": {
                "APIFY_TOKEN": "apify_api_xxxxx"
            }
        }
    }
}
```

Use `--dry-run` to preview changes without writing.

### Step 3: Pass Env Vars to Systemd

On Linux, the gateway runs as a systemd user service and does **not** inherit variables from `~/.bashrc`. Create a persistent environment file:

```bash
mkdir -p ~/.config/environment.d
echo 'APIFY_TOKEN=apify_api_xxxxx' > ~/.config/environment.d/apify.conf
systemctl --user import-environment APIFY_TOKEN
```

Repeat for each env var the skill requires.

### Step 4: Restart the Gateway

```bash
systemctl --user restart openclaw-gateway.service
```

### Step 5: Verify

Confirm the gateway detected the skill:

```bash
journalctl --user -u openclaw-gateway.service -n 50 --no-pager | grep -i "config change\|skill"
```

Test via Telegram. If the skill requires exec (most do), explicitly tell the agent:

> Use the exec tool to run: curl -s "https://api.example.com/test" -H "Authorization: Bearer $API_TOKEN"

If this works but a natural-language request does not, the issue is the LLM not choosing exec on its own. Smaller models (gpt-4o-mini) may need explicit exec instructions; larger models (gpt-4o, Claude) follow SKILL.md more reliably.

## Diagnosing Failures

Run the bundled diagnostic script on the user's host:

```bash
bash scripts/diagnose_skill.sh <skill-name>
```

It checks: config file exists, `tools` section present, `exec.host` set to `gateway`, `exec.ask` set to `off`, skill registered, env vars visible to systemd, and gateway running.

**For detailed troubleshooting by symptom**, read `references/troubleshooting.md`.

## Common Skill-Specific Patterns

### Apify Skill

- Env var: `APIFY_TOKEN`
- Test command: `curl -s "https://api.apify.com/v2/store?search=web+scraper&limit=3" -H "Authorization: Bearer $APIFY_TOKEN"`
- Alternative: Install the official plugin instead (`openclaw plugins install @apify/apify-openclaw-integration`) which provides a native `social_platforms` tool and does not require exec.

### Skills Using MCP (via MCPorter)

- If the user has `mcporter` configured, skills can also connect via MCP servers.
- MCP-based tools appear as native agent tools and do not require exec.
- Check `skills.entries.mcporter.env.MCPORTER_CONFIG` points to a valid config file.

### Skills Requiring Node.js or Python Packages

- Ensure the package is installed on the gateway host (not in a sandbox).
- Use `install.nodeManager` in `skills` config to set npm/pnpm/yarn preference.

## Security Considerations

With `security: "full"` and `ask: "off"`, the agent can run any command on the host machine without approval. This is appropriate for personal single-user setups. For shared or production environments, consider:

- Setting `ask: "auto"` to require approval for destructive commands
- Using `tools.deny` to block specific dangerous commands
- Running OpenClaw in a Docker sandbox instead of on the bare host
