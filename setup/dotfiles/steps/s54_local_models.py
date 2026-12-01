"""local-models: user-manager reload, the noctalia plugin and its bar button."""

from __future__ import annotations

import ast
import tomllib
from pathlib import Path

from ..cli import Context
from . import Step

BAR_KEY = "bar.default.end"
WIDGET = "local_models_toggle"
NOCTALIA_CONFIG = Path("noctalia/config.toml")
PLUGIN_ID = "arsolitt/local-models"
PLUGIN_SOURCE = "dots"
PLUGIN_PATH = Path("noctalia/plugins")


def _repo_bar_end(root: Path) -> list[str]:
    config = tomllib.loads((root / NOCTALIA_CONFIG).read_text(encoding="utf-8"))
    return list(config["bar"]["default"]["end"])


def _merged_bar_end(ctx: Context) -> list[str] | None:
    value = ctx.read(["noctalia", "msg", "config-get", BAR_KEY]).strip()
    try:
        parsed = ast.literal_eval(value)
    except (SyntaxError, ValueError):
        return None
    return parsed if isinstance(parsed, list) else None


def _plugin_source_names(ctx: Context) -> set[str]:
    output = ctx.read(["noctalia", "msg", "plugins", "source", "list"])
    return {line.split()[0] for line in output.splitlines() if line.split()}


def _plugin_enabled(ctx: Context) -> bool:
    output = ctx.read(["noctalia", "msg", "plugins", "list"])
    for line in output.splitlines():
        parts = line.split()
        if len(parts) >= 2 and parts[0] == PLUGIN_ID:
            return parts[-1] == "enabled"
    return False


def _ensure_plugin(ctx: Context) -> None:
    # The source points at the repo checkout, so the plugin is the tracked
    # artifact and Noctalia never owns a copy of it.
    if PLUGIN_SOURCE not in _plugin_source_names(ctx):
        ctx.run([
            "noctalia", "msg", "plugins", "source", "add",
            PLUGIN_SOURCE, "path", str(ctx.root / PLUGIN_PATH),
        ])

    if ctx.dry_run:
        ctx.run(["noctalia", "msg", "plugins", "enable", PLUGIN_ID])
        return

    if _plugin_enabled(ctx):
        ctx.log_skip(f"local-models: noctalia plugin {PLUGIN_ID} already enabled")
        return

    ctx.run(["noctalia", "msg", "plugins", "enable", PLUGIN_ID], check=False)
    if _plugin_enabled(ctx):
        ctx.log_ok(f"local-models: enabled noctalia plugin {PLUGIN_ID}")
    else:
        ctx.log_warn(f"local-models: could not enable noctalia plugin {PLUGIN_ID} — see noctalia logs")


def _run(ctx: Context) -> None:
    ctx.run(["systemctl", "--user", "daemon-reload"])

    if not ctx.ok(["pgrep", "-x", "noctalia"]):
        ctx.log_warn("local-models: noctalia is not running — bar button sync deferred to the next run")
        return

    _ensure_plugin(ctx)

    # bar.default.end is installer-managed in the settings.toml shadow: the repo
    # config keeps the widget list host-agnostic, hosts with the llama feature
    # append the toggle button here.
    desired = _repo_bar_end(ctx.root)
    if WIDGET not in desired:
        desired.append(WIDGET)
    if _merged_bar_end(ctx) == desired:
        ctx.log_skip("local-models: bar button already registered")
        return
    ctx.run(["noctalia", "msg", "config-set", BAR_KEY, repr(desired)])
    ctx.run(["noctalia", "msg", "config-reload"])


STEP = Step(
    name="local_models",
    title="register the local model service, plugin and bar button",
    requires=("local_models",),
    run=_run,
)
