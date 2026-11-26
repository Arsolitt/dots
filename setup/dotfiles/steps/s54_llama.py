"""llama-bonsai: user-manager reload and the noctalia bar toggle button."""

from __future__ import annotations

import ast
import tomllib
from pathlib import Path

from ..cli import Context
from . import Step

BAR_KEY = "bar.default.end"
WIDGET = "llama_toggle"
NOCTALIA_CONFIG = Path("noctalia/config.toml")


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


def _run(ctx: Context) -> None:
    ctx.run(["systemctl", "--user", "daemon-reload"])

    if not ctx.ok(["pgrep", "-x", "noctalia"]):
        ctx.log_warn("llama: noctalia is not running — bar button sync deferred to the next run")
        return

    # bar.default.end is installer-managed in the settings.toml shadow: the repo
    # config keeps the widget list host-agnostic, hosts with the llama feature
    # append the toggle button here.
    desired = _repo_bar_end(ctx.root)
    if WIDGET not in desired:
        desired.append(WIDGET)
    if _merged_bar_end(ctx) == desired:
        ctx.log_skip("llama: bar button already registered")
        return
    ctx.run(["noctalia", "msg", "config-set", BAR_KEY, repr(desired)])
    ctx.run(["noctalia", "msg", "config-reload"])


STEP = Step(
    name="llama",
    title="register the llama-bonsai service and its bar button",
    requires=("llama",),
    run=_run,
)
