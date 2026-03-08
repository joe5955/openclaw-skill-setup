#!/usr/bin/env python3
"""fix_openclaw_config.py — Patch openclaw.json to enable exec tool and register a skill.

Usage:
    python3 fix_openclaw_config.py [--skill SKILL_NAME] [--env KEY=VALUE ...]

Examples:
    # Just enable exec tool (no skill registration):
    python3 fix_openclaw_config.py

    # Enable exec tool and register the apify skill:
    python3 fix_openclaw_config.py --skill apify --env APIFY_TOKEN=apify_api_xxx

    # Register a skill with multiple env vars:
    python3 fix_openclaw_config.py --skill myskill --env API_KEY=abc123 --env SECRET=xyz
"""
import argparse
import json
import os
import shutil
import sys
from pathlib import Path

def find_config():
    """Locate openclaw.json in standard locations."""
    candidates = [
        Path.home() / ".openclaw" / "openclaw.json",
        Path.home() / ".config" / "openclaw" / "openclaw.json",
    ]
    for p in candidates:
        if p.exists():
            return p
    return None

def main():
    parser = argparse.ArgumentParser(description="Patch openclaw.json for skill setup")
    parser.add_argument("--skill", help="Skill name to register in skills.entries")
    parser.add_argument("--env", action="append", default=[],
                        help="KEY=VALUE env var for the skill (repeatable)")
    parser.add_argument("--config", help="Path to openclaw.json (auto-detected if omitted)")
    parser.add_argument("--dry-run", action="store_true", help="Print result without writing")
    args = parser.parse_args()

    config_path = Path(args.config) if args.config else find_config()
    if not config_path or not config_path.exists():
        print("ERROR: openclaw.json not found. Use --config to specify path.", file=sys.stderr)
        sys.exit(1)

    with open(config_path) as f:
        config = json.load(f)

    changes = []

    # 1. Ensure tools section with exec configured
    if "tools" not in config:
        config["tools"] = {}
        changes.append("Added 'tools' section")

    tools = config["tools"]
    if tools.get("profile") != "full":
        tools["profile"] = "full"
        changes.append("Set tools.profile = 'full'")

    if tools.get("allow") != ["*"]:
        tools["allow"] = ["*"]
        changes.append("Set tools.allow = ['*']")

    if "exec" not in tools:
        tools["exec"] = {}
        changes.append("Added tools.exec section")

    exec_cfg = tools["exec"]
    for key, val in [("host", "gateway"), ("security", "full"), ("ask", "off")]:
        if exec_cfg.get(key) != val:
            exec_cfg[key] = val
            changes.append(f"Set tools.exec.{key} = '{val}'")

    # 2. Register skill if requested
    if args.skill:
        if "skills" not in config:
            config["skills"] = {}
        if "entries" not in config["skills"]:
            config["skills"]["entries"] = {}

        entries = config["skills"]["entries"]
        if args.skill not in entries:
            entries[args.skill] = {}
            changes.append(f"Registered skill '{args.skill}'")

        if args.env:
            if "env" not in entries[args.skill]:
                entries[args.skill]["env"] = {}
            for pair in args.env:
                if "=" not in pair:
                    print(f"WARNING: Skipping malformed env '{pair}' (expected KEY=VALUE)",
                          file=sys.stderr)
                    continue
                k, v = pair.split("=", 1)
                entries[args.skill]["env"][k] = v
                changes.append(f"Set skills.entries.{args.skill}.env.{k}")

    if not changes:
        print("No changes needed — config already correct.")
        return

    output = json.dumps(config, indent=2)

    if args.dry_run:
        print("=== DRY RUN — would write: ===")
        print(output)
        print(f"\n=== Changes: {', '.join(changes)} ===")
        return

    # Backup before writing
    backup = config_path.with_suffix(".json.bak")
    shutil.copy2(config_path, backup)
    print(f"Backup saved: {backup}")

    with open(config_path, "w") as f:
        f.write(output + "\n")

    print(f"Updated: {config_path}")
    print(f"Changes: {', '.join(changes)}")
    print("\nNext step: restart the gateway:")
    print("  systemctl --user restart openclaw-gateway.service")
    print("  # or: openclaw gateway restart")

if __name__ == "__main__":
    main()
