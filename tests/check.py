"""Run the addon checks with Lua 5.1 from any working directory."""

import argparse
from pathlib import Path
import re
from shutil import which
import subprocess


ROOT = Path(__file__).resolve().parents[1]
COMPONENTS = {
    "chat_draft": "ChatDraft.lua",
    "guild_identity": "GuildIdentity.lua",
    "guild_management": ".",
    "guild_statistics": "GuildStatistics.lua",
    "localization": ".",
    "recruitment_model": "RecruitmentModel.lua",
    "recruitment_scan": ".",
    "recruitment_session": "RecruitmentSession.lua",
    "recruitment_window": "RecruitmentWindow.lua",
    "welcome": "GuildWelcomeForever.lua",
    "who": "WhoSearch.lua",
}
UI_MODES = (
    "runtime",
    "priority-runtime",
    "combat-runtime",
    "keyboard-fallback-runtime",
    "forever-invite-runtime",
    "resume-late-runtime",
    "hidden-login",
    "general-start-runtime",
    "general-relog-runtime",
    "resume-runtime",
    "stats-history-runtime",
    "badge-history-runtime",
    "language-runtime",
)
INVITE_OUTCOMES = (
    "offline",
    "declined",
    "auto-declined",
    "already-invited",
    "already-in-guild",
    "without-line-id",
    "typed-success",
    "submitted",
    "dismissed",
    "excluded",
)


def verify_version(executable):
    path = which(executable)
    if path is None:
        raise SystemExit(f"{executable}: install Lua 5.1 or pass the executable path")
    result = subprocess.run(
        [path, "-v"], cwd=ROOT, check=True, stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT, text=True,
    )
    if not re.search(r"\bLua 5\.1(?:\.\d+)?\b", result.stdout):
        raise SystemExit(f"{executable}: expected Lua 5.1, got {result.stdout.strip()!r}")
    return str(Path(path).resolve())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lua", default="lua5.1", help="Lua 5.1 interpreter")
    parser.add_argument("--luac", default="luac5.1", help="Lua 5.1 compiler")
    config = parser.parse_args()
    lua = verify_version(config.lua)
    luac = verify_version(config.luac)

    fixtures = {f"test_{name}.lua" for name in COMPONENTS} | {"test_recruitment_ui.lua"}
    actual_fixtures = {file.name for file in (ROOT / "tests").glob("test_*.lua")}
    if fixtures != actual_fixtures:
        raise SystemExit(
            f"Register Lua fixtures in this runner: {sorted(fixtures ^ actual_fixtures)}"
        )

    sources = sorted((*ROOT.glob("*.lua"), *(ROOT / "tests").glob("*.lua")))
    for source in sources:
        subprocess.run([luac, "-p", source.relative_to(ROOT)], cwd=ROOT, check=True)

    def test(name, *args):
        executable_args = [lua, f"tests/test_{name}.lua", *args]
        print(" ".join(executable_args[1:]), flush=True)
        subprocess.run(executable_args, cwd=ROOT, check=True)

    for name, argument in COMPONENTS.items():
        test(name, argument)
    test("recruitment_ui", ".")
    for mode in UI_MODES:
        test("recruitment_ui", ".", mode)
    for outcome in INVITE_OUTCOMES:
        test("recruitment_ui", ".", "forever-invite-runtime", outcome)
    tests = len(COMPONENTS) + 1 + len(UI_MODES) + len(INVITE_OUTCOMES)
    print(f"Passed Lua syntax checks for {len(sources)} files and {tests} test runs.")


if __name__ == "__main__":
    try:
        main()
    except OSError as error:
        raise SystemExit(f"Could not run Lua checks: {error}") from None
    except subprocess.CalledProcessError as error:
        raise SystemExit(error.returncode) from None
