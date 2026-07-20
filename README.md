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
- Local regular files only; URL and pseudo-protocol inputs are rejected
- Private temporary storage and mode-0600 output files
- Safe-by-default refusal to overwrite existing files

## Install

### Homebrew (local checkout)

Until a public release URL and tap exist:

```sh
brew install imagemagick python@3.14
make install PREFIX="$(brew --prefix)"
```

After the repository is published as a Homebrew tap:

```sh
brew tap grandAdmiralThrawn777/tap
brew install grandAdmiralThrawn777/tap/imgconvert
```

### Linux without Homebrew

Install Python 3.10 or newer and ImageMagick with the system package manager,
then:

```sh
sudo make install PREFIX=/usr/local
```

ImageMagick 7's `magick` command is preferred. On Linux, the `convert` command
from ImageMagick 6 is also supported for distributions that have not moved to
ImageMagick 7. Format availability still depends on how ImageMagick was built.

## Use

```sh
imgconvert input.png --to jpg
imgconvert sensitive.heic --to png --output sanitized.png --strip-metadata
imgconvert photo.tiff -t webp -q 90
imgconvert one.png two.png -t avif -o converted/ --strip-metadata
```

The original command style is preserved: one or more input images followed by
`--to FORMAT`, with an optional output file/directory. Run `imgconvert --help`
for the full command reference.

Multi-frame images remain multi-frame when the output is GIF, WebP, or TIFF.
For single-image output formats, the first frame or page is converted.

Metadata is not stripped unless `--strip-metadata` is present. The option
removes EXIF (including GPS/camera fields), XMP, IPTC, comments, color profiles,
and other nonessential profiles. Removing an ICC color profile can cause colors
to look slightly different in color-managed software. EXIF orientation is
applied to the pixels before it is removed, preserving the displayed rotation.

See [SECURITY.md](SECURITY.md) for the exact offline threat model and limits.

## Test

The test suite uses a fake ImageMagick executable, so unit tests do not need the
dependency:

```sh
make test
```

For an end-to-end check, install ImageMagick and convert a local sample in each
format you intend to support.

## Publishing the Homebrew formula

The included formula template becomes installable after the project has a
public release URL. First publish the source repository and tag `v0.1.0`, then
download that tag's archive and calculate its SHA-256. Generate the formula:

```sh
make dist
./scripts/render-homebrew-formula \
  0.1.0 \
  https://github.com/grandAdmiralThrawn777/imgconvert \
  https://github.com/grandAdmiralThrawn777/imgconvert/archive/refs/tags/v0.1.0.tar.gz \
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

## Publish to your GitHub account

The repository is prepared for the authenticated GitHub account
`grandAdmiralThrawn777`. To create and publish the public repository with the
GitHub CLI, run:

```sh
gh repo create imgconvert --public --source=. --remote=origin --push
git push origin v0.1.0
```

Pushing the version tag runs the release workflow, which tests the CLI and
attaches a source archive plus its SHA-256 checksum to the GitHub release.
