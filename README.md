# OpenClaw Skill Setup and Troubleshooting

> **Interactive Guide:** [View the full visual guide with step-by-step instructions](https://openclaw-skill-guide.manus.space)

A [Manus](https://manus.im) skill that automates the setup and troubleshooting of [ClawHub](https://clawhub.com) skills on [OpenClaw](https://openclaw.ai) instances running on Linux (systemd).

## The Problem

Installing a ClawHub skill (like Apify, web scrapers, etc.) on OpenClaw often results in the agent returning empty results, hallucinating responses, or throwing authentication errors. The root cause is almost always one of these:

1. **Missing `tools` section** in `openclaw.json` — the agent reads the skill's instructions but literally cannot execute shell commands
2. **`exec.host` not set to `"gateway"`** — exec silently defaults to a sandbox that doesn't exist
3. **Environment variables not visible to systemd** — setting `APIFY_TOKEN` in `~/.bashrc` does nothing for the gateway service
4. **Skill not registered** in `openclaw.json` — the gateway doesn't inject the skill's env vars

This skill provides scripts and documentation to fix all of these in minutes.

## What's Included

```
openclaw-skill-setup/
├── SKILL.md                          # Step-by-step setup guide
├── README.md                         # This file
├── references/
│   └── troubleshooting.md            # Symptom-to-fix lookup table
└── scripts/
    ├── fix_openclaw_config.py        # Auto-patches openclaw.json
    └── diagnose_skill.sh             # Checks all common failure points
```

## Quick Start

### 1. Diagnose an existing problem

```bash
bash scripts/diagnose_skill.sh apify
```

Output tells you exactly what's wrong:

```
=== OpenClaw Skill Diagnostic ===
[OK] Config file exists
[FAIL] 'tools' section MISSING — agent cannot run exec commands.
[FAIL] Skill 'apify' NOT registered in skills.entries
[WARN] APIFY_TOKEN NOT in systemd user environment
```

### 2. Fix everything in one command

```bash
python3 scripts/fix_openclaw_config.py --skill apify --env APIFY_TOKEN=your_token_here
```

This patches `openclaw.json` to:
- Add the `tools` section with `exec.host: "gateway"`, `security: "full"`, `ask: "off"`
- Register the skill with its environment variable
- Create a backup before writing

### 3. Pass env vars to systemd and restart

```bash
mkdir -p ~/.config/environment.d
echo 'APIFY_TOKEN=your_token_here' > ~/.config/environment.d/apify.conf
systemctl --user import-environment APIFY_TOKEN
systemctl --user restart openclaw-gateway.service
```

### 4. Test in Telegram

> Use the exec tool to run: curl -s "https://api.apify.com/v2/store?search=web+scraper&limit=3" -H "Authorization: Bearer $APIFY_TOKEN"

## The Required Config

This is what your `openclaw.json` needs (and what the script adds):

```json
{
  "tools": {
    "profile": "full",
    "allow": ["*"],
    "exec": {
      "host": "gateway",
      "security": "full",
      "ask": "off"
    }
  },
  "skills": {
    "entries": {
      "apify": {
        "env": {
          "APIFY_TOKEN": "your_token_here"
        }
      }
    }
  }
}
```

**Why each setting matters:**

| Setting | Value | Why |
|---------|-------|-----|
| `tools.profile` | `"full"` | Enables all tool categories including exec |
| `tools.allow` | `["*"]` | Allows all tools without restriction |
| `tools.exec.host` | `"gateway"` | Runs commands on host, not in a (nonexistent) sandbox |
| `tools.exec.security` | `"full"` | Allows curl, wget, git, npm, etc. |
| `tools.exec.ask` | `"off"` | No approval prompt (critical for Telegram/headless) |

## Model Behavior Note

Smaller models like `gpt-4o-mini` may not reliably choose to use the exec tool even when the skill's SKILL.md tells them to. If natural-language requests return empty results but explicit "use the exec tool to run..." commands work, the fix is either:

- Use a more capable model (gpt-4o, Claude)
- Phrase requests to explicitly mention running a command

## Security

With `security: "full"` and `ask: "off"`, the agent can run any command on the host without approval. This is appropriate for personal single-user setups. For shared environments, see the Security Considerations section in SKILL.md.

## Background

This skill was born from a real debugging session where we spent hours tracking down why an Apify skill returned empty results on a ThinkPad L430 running Ubuntu. The fix turned out to be two missing config blocks. We built this so nobody else has to go through that.

## License

MIT
