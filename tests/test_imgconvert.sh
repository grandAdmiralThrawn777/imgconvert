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
if [ "${1:-}" = identify ] || [ "${0##*/}" = identify ]; then
  printf '%s\n' "$@" >>"$MAGICK_TEST_LOG.identify"
  if [ "${MAGICK_TEST_IDENTIFY_FAIL:-0}" = 1 ]; then
    printf 'private GPS=123 secret-comment\n' >&2
    exit 1
  fi
  if [ "${MAGICK_TEST_IDENTIFY_WARN:-0}" = 1 ]; then
    printf 'private GPS=123 secret-comment\n' >&2
  fi
  previous=
  pattern=
  for argument do
    if [ "$previous" = -format ]; then pattern=$argument; fi
    previous=$argument
  done
  case "$pattern" in
    '%m|'*)
      if [ "${MAGICK_TEST_MALFORMED:-0}" = 1 ]; then
        printf 'invalid\n'
      elif [ "${MAGICK_TEST_EMPTY:-0}" != 1 ]; then
        printf 'TIFF|6|5|RightTop\n'
        if [ "${MAGICK_TEST_MULTIFRAME:-0}" = 1 ]; then printf 'TIFF|6|5|Undefined\n'; fi
      fi ;;
    '%[profiles]'*) printf '%s' "${MAGICK_TEST_PROFILES:-}" ;;
    *)
      if [ "$pattern" = "${MAGICK_TEST_PROPERTY:-}" ]; then
        printf 'private GPS=123 secret-comment'
      fi ;;
  esac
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
if grep -F -- 'info:-' "$MAGICK_TEST_LOG" >/dev/null; then
  printf '%s\n' "${MAGICK_TEST_DIMENSIONS:-6 5}"
fi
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
for value in memory 256MiB map 512MiB disk 1GiB width height 32768 list-length 256 time 120; do
  assert_contains "$value" "$MAGICK_TEST_LOG"
done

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
assert_contains "imgconvert 0.3.1" "$test_root/version.txt"

mode=$(stat -c "%a" "$output" 2>/dev/null || stat -f "%Lp" "$output")
[ "$mode" = 600 ] || fail "expected private output permissions, got $mode"

# Inspection never invokes conversion or prints private values.
rm "$MAGICK_TEST_LOG"
MAGICK_TEST_MULTIFRAME=1 MAGICK_TEST_PROFILES='exif,xmp,iptc,icc' \
  MAGICK_TEST_PROPERTY='%[EXIF:GPS*]%[GPS:*]' \
  "$project_root/bin/imgconvert" "$input" "$input2" --inspect-metadata >"$test_root/inspection.txt"
[ ! -e "$MAGICK_TEST_LOG" ] || fail "inspection invoked the converter"
assert_contains 'frame count: 2' "$test_root/inspection.txt"
assert_contains 'dimensions: 6x5' "$test_root/inspection.txt"
assert_contains 'orientation: RightTop' "$test_root/inspection.txt"
for metadata in EXIF GPS XMP IPTC ICC; do
  assert_contains "$metadata: present" "$test_root/inspection.txt"
done
assert_not_contains 'private GPS=123' "$test_root/inspection.txt"
assert_not_contains '[0]' "$MAGICK_TEST_LOG.identify"

expect_failure() {
  if "$project_root/bin/imgconvert" "$input" "$@" >"$test_root/error.txt" 2>&1; then
    fail "unexpected success: $*"
  fi
}
for option in '--to=png' '--output=elsewhere' --force --overwrite '--quality=90' \
    '--background=white' --strip-metadata '--redact=1x1+0+0' --sha256 \
    --optimize '--max-size=10MB' --verify-metadata --random-name; do
  expect_failure --inspect-metadata "$option"
  assert_contains 'rejects conversion-only flags' "$test_root/error.txt"
done
expect_failure
expect_failure -t png --verify-metadata
expect_failure -t png --random-name --force
expect_failure -t png --random-name -o "$output"
expect_failure -t png --random-name -o "$test_root/nonexistent/"

for limit in memory=0 disk=unlimited map=-1 time=0 time=1.5 frames=-2 width=0 \
    height=3MB unknown=1 memory=1TB memory=999999999999999999GiB memory time=99999999999; do
  expect_failure --inspect-metadata --limit "$limit"
done
"$project_root/bin/imgconvert" "$input" --inspect-metadata --limit memory=1MiB \
  --limit map=2MiB --limit disk=3MiB --limit width=10 --limit height=10 \
  --limit frames=2 --limit time=3 >/dev/null
for value in 1048576 2097152 3145728 list-length; do
  assert_contains "$value" "$MAGICK_TEST_LOG.identify"
done

for property in '%[EXIF:*]' '%[EXIF:GPS*]%[GPS:*]' '%[XMP:*]' '%[IPTC:*]' '%[ICC:*]%[ICM:*]' '%c'; do
  export MAGICK_TEST_PROPERTY="$property"
  expect_failure -t tiff -o "$test_root/unverified.tiff" --strip-metadata --verify-metadata
  [ ! -e "$test_root/unverified.tiff" ] || fail "private metadata was published"
  assert_not_contains 'secret-comment' "$test_root/error.txt"
done
unset MAGICK_TEST_PROPERTY
for profile in exif xmp iptc icc icm 8bim unknown; do
  export MAGICK_TEST_PROFILES="$profile"
  expect_failure -t png -o "$test_root/unverified.png" --strip-metadata --verify-metadata
done
unset MAGICK_TEST_PROFILES
for failure in MAGICK_TEST_IDENTIFY_FAIL MAGICK_TEST_IDENTIFY_WARN MAGICK_TEST_MALFORMED MAGICK_TEST_EMPTY; do
  export "$failure=1"
  expect_failure -t png -o "$test_root/unverified.png" --strip-metadata --verify-metadata
  expect_failure --inspect-metadata
  assert_not_contains 'private GPS=123' "$test_root/error.txt"
  unset "$failure"
done
[ ! -e "$test_root/unverified.png" ] || fail "unverified output was published"
export MAGICK_TEST_MULTIFRAME=1
expect_failure --inspect-metadata --limit frames=1
unset MAGICK_TEST_MULTIFRAME
expect_failure --inspect-metadata --limit width=5

rm "$MAGICK_TEST_LOG.identify"
"$project_root/bin/imgconvert" "$input" -t png -o "$test_root/verified.png" \
  --optimize --strip-metadata --verify-metadata --sha256 >"$test_root/verified.txt"
assert_contains '/optimized.png' "$MAGICK_TEST_LOG.identify"
assert_not_contains '[0]' "$MAGICK_TEST_LOG.identify"
assert_contains 'metadata verified' "$test_root/verified.txt"
python3 - "$test_root/verified.png" "$test_root/verified.txt" <<'PY'
import hashlib
import sys
from pathlib import Path
assert hashlib.sha256(Path(sys.argv[1]).read_bytes()).hexdigest() in Path(sys.argv[2]).read_text()
PY

mkdir "$test_root/random"
"$project_root/bin/imgconvert" "$input" "$input2" -t jpg --random-name \
  -o "$test_root/random" --sha256 >/dev/null
"$project_root/bin/imgconvert" "$input" -t png --random-name >/dev/null
python3 - "$test_root/random" "$test_root" <<'PY'
import re
import sys
from pathlib import Path
files = list(Path(sys.argv[1]).iterdir())
assert len(files) == 2
assert all(re.fullmatch(r"[0-9a-f]{32}\.jpg", f.name) for f in files)
assert all(f.stat().st_mode & 0o777 == 0o600 for f in files)
assert any(re.fullmatch(r"[0-9a-f]{32}\.png", f.name) for f in Path(sys.argv[2]).iterdir())
PY

"$project_root/bin/imgconvert" "$input" -t tiff -o "$test_root/redaction.tiff" \
  --redact 2x2+1+1 --redact 1x1+5+4 --verify-metadata >/dev/null
assert_contains 'rectangle 1,1 2,2' "$MAGICK_TEST_LOG"
assert_contains 'point 5,4' "$MAGICK_TEST_LOG"
assert_contains '-coalesce' "$MAGICK_TEST_LOG"
assert_contains '-auto-orient' "$MAGICK_TEST_LOG"
assert_contains '-strip' "$MAGICK_TEST_LOG"
assert_not_contains '[0]' "$MAGICK_TEST_LOG"
for rectangle in 2x2+5+4 1x1+0+5 0x1+1+1 1x1-1+0 1x0+0+0 malformed; do
  expect_failure -t png -o "$test_root/bad.png" --redact "$rectangle"
  [ ! -e "$test_root/bad.png" ] || fail "invalid redaction was published"
done
MAGICK_TEST_DIMENSIONS='6 5
1 1'
export MAGICK_TEST_DIMENSIONS
expect_failure -t tiff -o "$test_root/bad.tiff" --redact 2x2+0+0
unset MAGICK_TEST_DIMENSIONS
[ ! -e "$test_root/bad.tiff" ] || fail "redaction outside a later frame was published"

python3 "$project_root/tests/test_privacy.py" "$project_root/bin/imgconvert" "$test_root"

# Linux distributions with ImageMagick 6 expose `convert` instead of `magick`.
mv "$fake_bin/magick" "$fake_bin/convert"
ln -s convert "$fake_bin/identify"
ln -s "$(command -v grep)" "$fake_bin/grep"
PATH=$fake_bin "$project_root/bin/imgconvert" "$input" -t ico \
  -o "$test_root/fallback.ico" >/dev/null
[ -s "$test_root/fallback.ico" ] || fail "ImageMagick 6 command fallback failed"
PATH=$fake_bin "$project_root/bin/imgconvert" "$input" --inspect-metadata >/dev/null
PATH=$fake_bin "$project_root/bin/imgconvert" "$input" -t png -o "$test_root/fallback-verified.png" \
  --strip-metadata --verify-metadata >/dev/null
# Standalone inspection also works with only identify available.
mv "$fake_bin/convert" "$fake_bin/identify-only"
rm "$fake_bin/identify"
cp "$fake_bin/identify-only" "$fake_bin/identify"
PATH=$fake_bin "$project_root/bin/imgconvert" "$input" --inspect-metadata >/dev/null
rm "$fake_bin/identify"
PATH=$fake_bin expect_failure --inspect-metadata
assert_contains 'identify is required' "$test_root/error.txt"

if [ "${IMGCONVERT_TEST_REAL:-0}" = 1 ]; then
  PATH=$original_path
  magick=$(command -v magick || command -v convert)
  source=$test_root/pixels.png
  redacted=$test_root/redacted.png
  report=$test_root/redacted.txt
  "$magick" -size 6x5 xc:none -fill red -draw 'rectangle 0,0 4,3' \
    -set comment 'private text' "$source"
  "$project_root/bin/imgconvert" "$source" -t png -o "$redacted" \
    --redact 2x2+1+1 --redact 1x1+5+4 --redact 1x2+4+2 --optimize --verify-metadata --sha256 >"$report"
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
  "$magick" -size 6x5 xc:red \( -size 6x5 xc:blue -set comment 'private text' \) "$test_root/frames.tiff"
  "$project_root/bin/imgconvert" "$test_root/frames.tiff" -t tiff -o "$test_root/redacted-frames.tiff" \
    --redact 2x2+1+1 --verify-metadata >/dev/null
  "$magick" "$test_root/redacted-frames.tiff" -depth 8 rgba:"$test_root/frames.rgba"
  python3 - "$test_root/frames.rgba" <<'PY'
import sys
from pathlib import Path
pixels = Path(sys.argv[1]).read_bytes()
assert len(pixels) == 6 * 5 * 4 * 2
for frame, color in enumerate(((255, 0, 0, 255), (0, 0, 255, 255))):
    for y in range(5):
        for x in range(6):
            offset = (frame * 30 + y * 6 + x) * 4
            expected = (0, 0, 0, 255) if 1 <= x <= 2 and 1 <= y <= 2 else color
            assert pixels[offset:offset + 4] == bytes(expected)
PY
  "$project_root/bin/imgconvert" "$test_root/frames.tiff" --inspect-metadata >"$test_root/real-inspect.txt"
  assert_contains 'frame count: 2' "$test_root/real-inspect.txt"
  assert_contains 'comments: present' "$test_root/real-inspect.txt"
  assert_not_contains 'private text' "$test_root/real-inspect.txt"

  # Construct a small, known EXIF GPS IFD and XMP profile in a JPEG APP1 segment.
  "$magick" -size 6x5 xc:red "$test_root/gps.jpg"
  python3 - "$test_root/gps.jpg" <<'PY'
import struct
import sys
from pathlib import Path

exif = b'Exif\0\0II' + struct.pack('<HIH', 42, 8, 1)
exif += struct.pack('<HHII', 0x8825, 4, 1, 26) + struct.pack('<I', 0)
exif += struct.pack('<H', 2) + struct.pack('<HHI', 1, 2, 2) + b'N\0\0\0'
exif += struct.pack('<HHII', 2, 5, 3, 56) + struct.pack('<I', 0)
exif += struct.pack('<IIIIII', 51, 1, 30, 1, 0, 1)
xmp = (
    b'http://ns.adobe.com/xap/1.0/\0'
    b'<x:xmpmeta xmlns:x="adobe:ns:meta/">'
    b'<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">'
    b'<rdf:Description xmlns:exif="http://ns.adobe.com/exif/1.0/" '
    b'exif:GPSLatitude="private-gps-token"/></rdf:RDF></x:xmpmeta>'
)
path = Path(sys.argv[1])
image = path.read_bytes()
segments = b''.join(b'\xff\xe1' + struct.pack('>H', len(p) + 2) + p for p in (exif, xmp))
path.write_bytes(image[:2] + segments + image[2:])
PY
  "$project_root/bin/imgconvert" "$test_root/gps.jpg" --inspect-metadata >"$test_root/gps.txt"
  for metadata in EXIF GPS XMP; do
    assert_contains "$metadata: present" "$test_root/gps.txt"
  done
  assert_not_contains 'private-gps-token' "$test_root/gps.txt"
  assert_not_contains '51/1' "$test_root/gps.txt"
  "$project_root/bin/imgconvert" "$test_root/gps.jpg" -t png -o "$test_root/gps-clean.png" \
    --redact 1x1+0+0 --verify-metadata >/dev/null
  "$project_root/bin/imgconvert" "$test_root/gps-clean.png" --inspect-metadata >"$test_root/gps-clean.txt"
  for metadata in EXIF GPS XMP; do
    assert_contains "$metadata: absent" "$test_root/gps-clean.txt"
  done
  if "$project_root/bin/imgconvert" "$test_root/gps.jpg" -t png -o "$test_root/too-wide.png" \
    --limit width=2 >/dev/null 2>&1; then
    fail "ImageMagick did not enforce the width limit"
  fi
  [ ! -e "$test_root/too-wide.png" ] || fail "resource failure published an output"
fi

printf 'All imgconvert tests passed.\n'
