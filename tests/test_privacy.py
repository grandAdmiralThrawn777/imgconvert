"""Exercise publication races and failures without probabilistic tests."""

import importlib.machinery
import importlib.util
import os
import subprocess
import sys
from pathlib import Path
from unittest.mock import patch

loader = importlib.machinery.SourceFileLoader("imgconvert", sys.argv[1])
spec = importlib.util.spec_from_loader(loader.name, loader)
assert spec is not None
cli = importlib.util.module_from_spec(spec)
sys.modules[loader.name] = cli
loader.exec_module(cli)
root = Path(sys.argv[2])
source = root / "private photo.jpg"
limits = cli.DEFAULT_LIMITS.copy()


def convert(target, *, random=False, force=False, verify=False, optimize=False, max_size=None):
    return cli.run_magick(
        source, target, "png", 90, 90, "white", True, [], True,
        optimize, max_size, force, verify, random, limits,
    )


def fails(function, message):
    try:
        function()
    except RuntimeError as exc:
        assert message in str(exc), str(exc)
    else:
        raise AssertionError("operation unexpectedly succeeded")


occupied = root / ("a" * 32 + ".png")
occupied.write_bytes(b"keep me")
replacement = "b" * 32
with patch.object(cli.secrets, "token_hex", return_value=replacement) as token:
    result = convert(occupied, random=True)
    token.assert_called_once_with(16)
assert occupied.read_bytes() == b"keep me"
assert result.output == root / (replacement + ".png")
assert result.output.read_bytes() == b"fake image bytes"
with patch.object(cli.secrets, "token_hex", return_value="a" * 32):
    fails(lambda: convert(occupied, random=True), "unique random")
fails(lambda: convert(occupied), "refusing to replace")
assert occupied.read_bytes() == b"keep me"

# Failed verification preserves even an explicitly replaceable destination.
with patch.dict(os.environ, {"MAGICK_TEST_IDENTIFY_FAIL": "1"}):
    fails(lambda: convert(occupied, force=True, verify=True), "inspection failed")
assert occupied.read_bytes() == b"keep me"
assert not list(root.glob(".imgconvert-*")), "scratch leaked on failure"

# All real subprocesses, including inspection, have bounded timeouts.
with patch.object(cli.subprocess, "run", side_effect=subprocess.TimeoutExpired("magick", 1)) as run:
    fails(lambda: cli.run_command(["magick"], {}, 1), "1-second time limit")
    assert run.call_args.kwargs["timeout"] == 1
    fails(lambda: cli.inspect_metadata(source, "JPEG", limits, {}), "120-second time limit")
with patch.object(cli.subprocess, "run", side_effect=FileNotFoundError):
    fails(lambda: cli.run_command(["magick"], {}, 1), "Could not execute")

# Verification follows optimizer fallback and maximum-size selection.
identify_log = Path(os.environ["MAGICK_TEST_LOG"] + ".identify")
identify_log.write_text("")
with patch.dict(os.environ, {"MAGICK_TEST_FAIL_OPTIMIZE": "1"}):
    convert(root / "verified-fallback.png", verify=True, optimize=True)
assert "/converted.png" in identify_log.read_text()
assert "/optimized.png" not in identify_log.read_text()
identify_log.write_text("")
with patch.dict(os.environ, {"MAGICK_TEST_SIZE_BY_QUALITY": "1"}):
    result = cli.run_magick(
        source, root / "verified-size.webp", "webp", 90, 90, "white", True, [], True,
        False, 50, False, True, False, limits,
    )
assert result.selected_quality == 50
assert "/quality-50.webp" in identify_log.read_text()
assert not list(root.glob(".imgconvert-*")), "scratch leaked on success"
