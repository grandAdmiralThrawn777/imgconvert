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
for last do :; done
output=${last#*:}
printf 'fake image bytes' >"$output"
EOF
chmod +x "$fake_bin/magick"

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
assert_contains "imgconvert 0.1.0" "$test_root/version.txt"

mode=$(stat -f '%Lp' "$output" 2>/dev/null || stat -c '%a' "$output")
[ "$mode" = 600 ] || fail "expected private output permissions, got $mode"

# Linux distributions with ImageMagick 6 expose `convert` instead of `magick`.
mv "$fake_bin/magick" "$fake_bin/convert"
"$project_root/bin/imgconvert" "$input" -t ico -o "$test_root/fallback.ico" >/dev/null
[ -s "$test_root/fallback.ico" ] || fail "ImageMagick 6 command fallback failed"

printf 'All imgconvert tests passed.\n'
