#!/bin/sh
#
# Copyright 2026 Finley Burns
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     https://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

set -eu

project_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
test_root=$(mktemp -d "${TMPDIR:-/tmp}/imgconvert-test.XXXXXX")

cleanup() {
  rm -rf "$test_root"
}
trap cleanup EXIT HUP INT TERM

fake_bin=$test_root/bin
mkdir "$fake_bin"

cat >"$fake_bin/magick" <<'EOF'
#!/bin/sh
if [ "${1:-}" = "-version" ]; then
  printf 'Version: ImageMagick 7 test double\n'
  exit 0
fi
: "${MAGICK_TEST_LOG:?}"
printf '%s\n' "$@" >"$MAGICK_TEST_LOG"
quality=
previous=
for argument do
  if [ "$previous" = "-quality" ]; then
    quality=$argument
  fi
  previous=$argument
  last=$argument
done
output=${last#*:}
if [ "${MAGICK_TEST_SIZE_BY_QUALITY:-}" = 1 ]; then
  dd if=/dev/zero of="$output" bs=1 count="$quality" 2>/dev/null
  exit 0
fi
if [ "${MAGICK_TEST_FAIL_OPTIMIZE:-}" = 1 ] && \
    grep -F -- 'png:compression-level=9' "$MAGICK_TEST_LOG" >/dev/null; then
  printf 'x' >"$output"
  exit 1
fi
if grep -F -- 'png:compression-level=9' "$MAGICK_TEST_LOG" >/dev/null; then
  printf 'opt' >"$output"
else
  printf 'fake image bytes' >"$output"
fi
EOF
chmod +x "$fake_bin/magick"

original_path=$PATH
python=$(command -v python3)
ln -s "$python" "$fake_bin/python3"
PATH=$fake_bin:/usr/bin:/bin
export PATH
MAGICK_TEST_LOG=$test_root/magick.log
export MAGICK_TEST_LOG

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

assert_contains() {
  grep -F -- "$1" "$2" >/dev/null || fail "expected '$1' in $2"
}

assert_not_contains() {
  if grep -F -- "$1" "$2" >/dev/null; then
    fail "did not expect '$1' in $2"
  fi
}

input="$test_root/private photo.jpg"
printf 'input' >"$input"

output=$test_root/result.png
"$project_root/bin/imgconvert" "$input" --to png --output "$output" --strip-metadata >/dev/null
[ -s "$output" ] || fail "output was not created"
assert_contains "JPEG:" "$MAGICK_TEST_LOG"
assert_contains "private photo.jpg" "$MAGICK_TEST_LOG"
assert_contains "[0]" "$MAGICK_TEST_LOG"
assert_contains "-auto-orient" "$MAGICK_TEST_LOG"
assert_contains "-orient" "$MAGICK_TEST_LOG"
assert_contains "Undefined" "$MAGICK_TEST_LOG"
assert_contains "-strip" "$MAGICK_TEST_LOG"
assert_contains "png:exclude-chunk=all" "$MAGICK_TEST_LOG"
assert_contains "PNG:" "$MAGICK_TEST_LOG"

output2=$test_root/result.webp
"$project_root/bin/imgconvert" "$input" -t webp -o "$output2" --quality 87 >/dev/null
assert_contains "-quality" "$MAGICK_TEST_LOG"
assert_contains "87" "$MAGICK_TEST_LOG"
assert_not_contains "-strip" "$MAGICK_TEST_LOG"

optimized_output=$test_root/optimized.png
"$project_root/bin/imgconvert" "$input" -t png -o "$optimized_output" \
  --optimize >"$test_root/optimized.txt"
assert_contains "png:compression-level=9" "$MAGICK_TEST_LOG"
assert_contains "png:compression-filter=5" "$MAGICK_TEST_LOG"
assert_contains "-quality" "$MAGICK_TEST_LOG"
assert_contains "90" "$MAGICK_TEST_LOG"
assert_not_contains "-resize" "$MAGICK_TEST_LOG"
assert_contains "optimized: saved" "$test_root/optimized.txt"
[ "$(wc -c <"$optimized_output" | tr -d ' ')" = 3 ] || \
  fail "smaller optimized candidate was not selected"

"$project_root/bin/imgconvert" "$input" -t webp \
  -o "$test_root/auto-quality.webp" --optimize >/dev/null
assert_contains "webp:method=6" "$MAGICK_TEST_LOG"
assert_contains "85" "$MAGICK_TEST_LOG"

MAGICK_TEST_FAIL_OPTIMIZE=1 \
  "$project_root/bin/imgconvert" "$input" -t png \
  -o "$test_root/optimizer-fallback.png" --optimize >/dev/null
[ "$(wc -c <"$test_root/optimizer-fallback.png" | tr -d ' ')" = 16 ] || \
  fail "partial output from a failed optimizer was selected"

MAGICK_TEST_SIZE_BY_QUALITY=1 \
  "$project_root/bin/imgconvert" "$input" -t webp \
  -o "$test_root/max-size.webp" --max-size 50B >"$test_root/max-size.txt"
[ "$(wc -c <"$test_root/max-size.webp" | tr -d ' ')" = 50 ] || \
  fail "maximum-size search did not select the highest fitting quality"
assert_contains "max-size: 50 B / 50B; quality 50" "$test_root/max-size.txt"
assert_not_contains "-resize" "$MAGICK_TEST_LOG"

MAGICK_TEST_SIZE_BY_QUALITY=1 \
  "$project_root/bin/imgconvert" "$input" -t webp \
  -o "$test_root/already-small.webp" --max-size 100B \
  >"$test_root/already-small.txt"
[ "$(wc -c <"$test_root/already-small.webp" | tr -d ' ')" = 90 ] || \
  fail "quality was lowered even though the standard output fit the maximum"
assert_contains "quality 90" "$test_root/already-small.txt"

if "$project_root/bin/imgconvert" "$input" -t png \
    -o "$test_root/impossible.png" --max-size 2B >/dev/null 2>&1; then
  fail "impossible lossless maximum size was accepted"
fi
[ ! -e "$test_root/impossible.png" ] || \
  fail "an oversized lossless output was left behind"

if "$project_root/bin/imgconvert" "$input" -t webp \
    -o "$test_root/invalid-size.webp" --max-size ten >/dev/null 2>&1; then
  fail "invalid maximum size was accepted"
fi

if "$project_root/bin/imgconvert" "$input" -t webp -o "$output2" >/dev/null 2>&1; then
  fail "existing output was overwritten without --overwrite"
fi

"$project_root/bin/imgconvert" "$input" -t webp -o "$output2" --overwrite >/dev/null

if "$project_root/bin/imgconvert" "https://example.com/secret.jpg" -t png -o "$test_root/nope.png" >/dev/null 2>&1; then
  fail "remote URL was accepted as input"
fi

"$project_root/bin/imgconvert" "$input" --format bmp -o "$test_root/no-extension" >/dev/null
assert_contains "BMP:" "$MAGICK_TEST_LOG"

single_dir="$test_root/single-output/"
"$project_root/bin/imgconvert" "$input" -t png -o "$single_dir" >/dev/null
[ -s "${single_dir}private photo.png" ] || fail "trailing-slash output directory was not honored"

input2="$test_root/second.png"
printf 'input' >"$input2"
batch_dir="$test_root/batch"
"$project_root/bin/imgconvert" "$input" "$input2" -t tiff -o "$batch_dir" --strip-metadata >/dev/null
[ -s "$batch_dir/private photo.tiff" ] || fail "first batch output was not created"
[ -s "$batch_dir/second.tiff" ] || fail "second batch output was not created"
assert_not_contains "[0]" "$MAGICK_TEST_LOG"

"$project_root/bin/imgconvert" --version >"$test_root/version.txt"
assert_contains "imgconvert 0.2.0" "$test_root/version.txt"

python3 - "$output" <<'PY'
import stat
import sys
from pathlib import Path

mode = stat.S_IMODE(Path(sys.argv[1]).stat().st_mode)
assert mode == 0o600, f"expected private output permissions, got {mode:o}"
PY

# Linux distributions with ImageMagick 6 expose `convert` instead of `magick`.
mv "$fake_bin/magick" "$fake_bin/convert"
ln -s "$(command -v grep)" "$fake_bin/grep"
PATH=$fake_bin "$project_root/bin/imgconvert" "$input" -t ico \
  -o "$test_root/fallback.ico" >/dev/null
[ -s "$test_root/fallback.ico" ] || fail "ImageMagick 6 command fallback failed"

if [ "${IMGCONVERT_TEST_REAL:-0}" = 1 ]; then
  PATH=$original_path
  magick=$(command -v magick || command -v convert)
  source=$test_root/pixels.png
  redacted=$test_root/redacted.png
  report=$test_root/redacted.txt
  "$magick" -size 6x5 xc:none -fill red -draw 'rectangle 0,0 4,3' \
    -set comment 'private text' "$source"
  "$project_root/bin/imgconvert" "$source" -t png -o "$redacted" \
    --redact 2x2+1+1 --redact 1x1+5+4 --redact 1x2+4+2 --optimize --sha256 >"$report"
  "$magick" "$redacted" -depth 8 rgba:"$test_root/redacted.rgba"
  "$magick" "$redacted" -format '%c' info: >"$test_root/comment.txt"
  [ ! -s "$test_root/comment.txt" ] || fail "redacted output retained the comment"
  python3 - "$redacted" "$report" "$test_root/redacted.rgba" <<'PY'
import hashlib
import sys
from pathlib import Path

image, report, rgba = map(Path, sys.argv[1:])
pixels = bytearray()
for y in range(5):
    for x in range(6):
        if (1 <= x <= 2 and 1 <= y <= 2) or (x, y) == (5, 4) or (x == 4 and 2 <= y <= 3):
            pixels.extend((0, 0, 0, 255))
        elif x <= 4 and y <= 3:
            pixels.extend((255, 0, 0, 255))
        else:
            pixels.extend((0, 0, 0, 0))
assert rgba.read_bytes() == pixels, "unexpected pixels inside or outside the redactions"
assert f"SHA-256: {hashlib.sha256(image.read_bytes()).hexdigest()}" in report.read_text()
PY

  oriented=$test_root/oriented.tiff
  "$magick" -size 4x3 xc:red -fill blue -draw 'rectangle 0,0 1,0' \
    -orient RightTop "$oriented"
  "$project_root/bin/imgconvert" "$oriented" -t png -o "$test_root/oriented.png" \
    --redact 1x2+2+0 >/dev/null
  "$magick" "$test_root/oriented.png" -depth 8 rgb:"$test_root/oriented.rgb"
  [ "$("$magick" "$test_root/oriented.png" -format '%wx%h' info:)" = 3x4 ] || \
    fail "redaction output has the wrong orientation"
  python3 - "$test_root/oriented.rgb" <<'PY'
import sys
from pathlib import Path

red = bytes((255, 0, 0))
black = bytes(3)
assert Path(sys.argv[1]).read_bytes() == (red * 2 + black) * 2 + red * 6
PY

  for rectangle in 2x2+5+4 1x1+0+5 0x1+1+1 1x1-1+0; do
    if "$project_root/bin/imgconvert" "$source" -t png -o "$test_root/bad.png" \
      --redact "$rectangle" >/dev/null 2>&1; then
      fail "accepted invalid redaction $rectangle"
    fi
    [ ! -e "$test_root/bad.png" ] || fail "invalid redaction created output"
  done
  if "$project_root/bin/imgconvert" "$source" -t gif -o "$test_root/bad.gif" \
    --redact 1x1+0+0 >/dev/null 2>&1; then
    fail "accepted a redaction with non-PNG output"
  fi
fi

printf 'All imgconvert tests passed.\n'
