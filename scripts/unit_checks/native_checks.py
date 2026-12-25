"""Run native test drivers only in fresh workspaces under project artifacts."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

from verify_records import supporting_files
from probe import HERE, ROOT, scratch_root, sha


def preflight(shell):
    # Run the repository's boundary before parsing any of the PowerShell subjects.
    cmd = r'''
$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
& (Join-Path $root 'scripts/Initialize-CodexUtf8Boundary.ps1')
$changed = @(Get-ChildItem 'scripts/unit_checks' -File -Filter '*.ps1' | ForEach-Object {
    'scripts/unit_checks/' + $_.Name
    foreach ($line in [IO.File]::ReadLines($_.FullName)) {
        if ($line -match "^Test-Unit '([^']+)' ") { $Matches[1] }
    }
})
$changed += @('scripts/Initialize-CodexUtf8Boundary.ps1','scripts/Test-RepositoryTextEncoding.ps1',
              'scripts/Get-CodexGitChangedPaths.ps1','scripts/Resolve-CodexRunRoot.ps1')
$changed += @(Get-ChildItem 'skills/codex-self-evolution/subskills/resource-economy' -Filter '*.ps1' | ForEach-Object {
    'skills/codex-self-evolution/subskills/resource-economy/' + $_.Name
})
$changed += @(Get-ChildItem 'skills/codex-file-organization/scripts' -Filter '*.ps1' | ForEach-Object {
    'skills/codex-file-organization/scripts/' + $_.Name
})
$changed += @(Get-ChildItem 'skills/codex-error-feedback/scripts' -Filter '*.ps1' | ForEach-Object {
    'skills/codex-error-feedback/scripts/' + $_.Name
})
$scan = & (Join-Path $root 'scripts/Test-RepositoryTextEncoding.ps1') -RepositoryRoot $root -ChangedPath $changed -RecordErrorFeedback -LocalErrorFeedbackOnly | ConvertFrom-Json
if ($scan.status -ne 'passed') { throw 'PowerShell source encoding failed.' }
'''
    subprocess.run([shell, "-NoLogo", "-NoProfile", "-NonInteractive", "-Command", cmd],
                   cwd=ROOT, check=True, timeout=180)


def run(name, output, shell, temp):
    browser = name == "browser"
    test = HERE / ("test_browser.mjs" if browser else "Test-" + name + ".ps1")
    if test.parent != HERE or not test.is_file() or not test.resolve().is_relative_to(HERE):
        raise ValueError(name)
    inputs = supporting_files(test)
    start = time.perf_counter()
    with tempfile.TemporaryDirectory(dir=temp, prefix="unit-") as folder:
        env = {key: val for key, val in os.environ.items() if key.upper() in {
            "PATH", "PATHEXT", "SYSTEMROOT", "SYSTEMDRIVE", "WINDIR", "COMSPEC", "PSMODULEPATH",
            "LANG", "NUMBER_OF_PROCESSORS", "PROCESSOR_ARCHITECTURE", "PROGRAMFILES", "PROGRAMFILES(X86)"}}
        env.update(HOME=folder, USERPROFILE=folder, APPDATA=folder, LOCALAPPDATA=folder,
                   TEMP=folder, TMP=folder, TMPDIR=folder, GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
                   GIT_TERMINAL_PROMPT="0", PYTHONUTF8="1", PYTHONDONTWRITEBYTECODE="1", CI="true")
        if browser:
            cmd = ["node", str(test)]
        else:
            cmd = [shell, "-NoLogo", "-NoProfile", "-NonInteractive", "-File", str(test)]
        result = subprocess.run(cmd, env=env, cwd=folder, capture_output=True, timeout=360,
                                encoding="utf-8", errors="replace")
    try:
        payload = json.loads(result.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError) as exc:
        raise RuntimeError(result.stdout[-650:] + result.stderr[-800:]) from exc
    if inputs != supporting_files(test):
        raise RuntimeError("Validator inputs changed during " + name)
    payload["inputs"] = inputs
    rows = payload["rows"]
    if not rows or payload["validator"].lower() != sha(test):
        raise RuntimeError("No checks or changed validator")
    payload["elapsed"] = round(time.perf_counter() - start, 4)
    dest = output / (name + ".json")
    if dest.is_symlink() or dest.resolve().parent != output:
        raise ValueError(dest)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=output, delete=False) as handle:
        json.dump(payload, handle, ensure_ascii=False, indent=2)
    Path(handle.name).replace(dest)
    bad = [r for r in rows if r["status"] != "passed"]
    print(f"{name}: {len(rows)-len(bad)}/{len(rows)} passed")
    for row in bad:
        print(row["case"], row["trace"][:360])
    return bool(bad) or bool(result.returncode)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("names", nargs="+")
    parser.add_argument("--shell", choices=["pwsh", "powershell"], default="pwsh")
    parser.add_argument("--output", type=Path, default=ROOT / "artifacts/module-checks")
    args = parser.parse_args()
    output = args.output.resolve()
    if not output.is_relative_to(ROOT / "artifacts"):
        parser.error("Use the project artifacts directory")
    output.mkdir(exist_ok=True, parents=True)
    if set(args.names) != {"browser"}:
        preflight(args.shell)
    temp = scratch_root(args.shell)
    sys.exit(int(any([run(suite, output, args.shell, temp) for suite in args.names])))
