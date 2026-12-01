# imgconvert

`imgconvert` is a small macOS/Linux command-line tool for changing raster image
formats locally. It does not upload images, make network requests, collect
analytics, or accept remote URLs.

It uses ImageMagick for decoding and encoding and adds a deliberately narrow,
local-only interface around it.

## Features

- macOS and Linux support
- JPEG, PNG, WebP, AVIF, HEIC/HEIF, TIFF, GIF, BMP, and ICO
- Explicit `--strip-metadata` privacy option
- Solid pixel redaction for screenshots and photos exported as PNG
- Optional SHA-256 digests for checking shared copies
- Automatic, visually conservative `--optimize` mode
- Optional maximum output size with `--max-size`
- Local regular files only; URL and pseudo-protocol inputs are rejected
- Private temporary storage and mode-0600 output files
- Safe-by-default refusal to overwrite existing files

## Install

### Homebrew

```sh
brew tap grandAdmiralThrawn777/tap
brew install grandAdmiralThrawn777/tap/imgconvert
```

### From a GitHub release

Download the source archive and checksum file from
[GitHub Releases](https://github.com/grandAdmiralThrawn777/imgconvert/releases/latest).
Verify the archive in the download directory.

```sh
sha256sum -c imgconvert-SHA256SUMS.txt     # Linux
shasum -a 256 -c imgconvert-SHA256SUMS.txt # macOS
```

Install Python 3.10 or newer and ImageMagick with the system package manager,
then extract the verified archive and run this from the extracted directory.

```sh
sudo make install PREFIX=/usr/local
```

ImageMagick 7's `magick` command is preferred. On Linux, the `convert` command
from ImageMagick 6 is also supported for distributions that have not moved to
ImageMagick 7. Format availability still depends on how ImageMagick was built.

Python 3.10 and newer are supported, including Python 3.15. CI tests both
Python 3.10 and 3.15 on macOS and Linux; the Homebrew formula uses Python 3.15.

## Use

```sh
imgconvert input.png --to jpg
imgconvert sensitive.heic --to png --output sanitized.png --strip-metadata
imgconvert photo.tiff -t webp -q 90
imgconvert large.png -t png --optimize
imgconvert upload.png -t webp --max-size 10MB
imgconvert one.png two.png -t avif -o converted/ --strip-metadata
imgconvert screenshot.png -t png -o share.png --redact 240x40+20+80 --sha256
```

The original command style is preserved: one or more input images followed by
`--to FORMAT`, with an optional output file/directory. Run `imgconvert --help`
for the full command reference.

Multi-frame images remain multi-frame when the output is GIF, WebP, or TIFF.
For single-image output formats, the first frame or page is converted.

`--optimize` tries both the standard conversion and a slower, format-aware
encoding, then keeps the smaller file. It never resizes the image. When no
quality is supplied, lossy formats use a visually conservative quality of 85
for the optimized candidate instead of the normal default of 90; pass
`--quality` to choose your own threshold. An explicitly requested quality is
never lowered. For lossless formats such as PNG and TIFF, optimization changes
only the compression method. Because the normal result is retained whenever it
is smaller, optimization cannot increase the output file size. Metadata is
preserved unless `--strip-metadata` is also supplied.

`--max-size` accepts decimal units (`KB`, `MB`, `GB`), binary units (`KiB`,
`MiB`, `GiB`), or a raw byte count. If the normal lossy output exceeds the
limit, `imgconvert` tries the more efficient encoder settings and searches for
the highest quality from 1 through the normal/requested quality that actually
fits. The dimensions are never changed. If a lossless PNG, TIFF, GIF, BMP, or
ICO cannot meet the limit through lossless compression alone, conversion fails
without creating an oversized output. `--max-size` can be combined with
`--optimize`, `--quality`, and `--strip-metadata`.

Metadata is not stripped unless `--strip-metadata` is present. The option
removes EXIF (including GPS/camera fields), XMP, IPTC, comments, color profiles,
and other nonessential profiles. Removing an ICC color profile can cause colors
to look slightly different in color-managed software. EXIF orientation is
applied to the pixels before it is removed, preserving the displayed rotation.

`--redact WIDTHxHEIGHT+X+Y` replaces a rectangle with opaque black pixels.
Measure from the top-left corner of the image after orientation is applied.
Repeat the flag to cover multiple regions. Every rectangle must fit within
the image. Redaction exports the first frame or page to PNG and automatically
strips metadata. Open the exported PNG to check the covered areas before sharing.

`--sha256` reports a digest of each finished file, including when an optimized
version is selected. Compare it with a digest from a trusted source to check
that a shared copy has the same bytes.

See [SECURITY.md](SECURITY.md) for the exact offline threat model and limits.

## Test

The test suite uses a fake ImageMagick executable, so unit tests do not need the
dependency:

```sh
make test
```

With ImageMagick installed, run `IMGCONVERT_TEST_REAL=1 make test` to check
redaction against decoded pixels, metadata removal, and the reported checksum.

## Publishing the Homebrew formula

Push a version tag that matches `imgconvert --version` to trigger the GitHub
release workflow. Download the attached source archive and verify its SHA-256
before generating the tap formula. For example, for version 0.2.0:

```sh
./scripts/render-homebrew-formula \
  0.2.0 \
  https://github.com/grandAdmiralThrawn777/imgconvert \
  https://github.com/grandAdmiralThrawn777/imgconvert/releases/download/v0.2.0/imgconvert-0.2.0.tar.gz \
  SHA256_FROM_THE_RELEASE \
  Apache-2.0
```

Copy the generated `Formula/imgconvert.rb` to a tap repository named
`grandAdmiralThrawn777/homebrew-tap`, commit it there, and test it with:

```sh
brew install --build-from-source grandAdmiralThrawn777/tap/imgconvert
brew test grandAdmiralThrawn777/tap/imgconvert
brew audit --strict grandAdmiralThrawn777/tap/imgconvert
```

Homebrew downloads formula sources and dependencies during installation; the
installed converter does not access the network during use.

## License

The CLI is licensed under [Apache-2.0](LICENSE). It may be used commercially,
modified, and redistributed under that license's terms. Runtime dependencies
are installed separately; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Copyright 2026 Finley Burns.
