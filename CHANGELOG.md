# Changelog

All notable changes to this project will be documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2026-12-01

### Changed

- Homebrew packaging now uses Python 3.15. CI explicitly tests Python 3.10
  and 3.15 on macOS/Linux and Python 3.15 for the Windows entry point.

### Added

- Optional `--optimize` mode that tries a slower, format-aware encoding and
  keeps it only when it reduces the output size, using a conservative quality
  default of 85 for lossy formats unless an explicit quality is supplied.
- Optional `--max-size` limit with decimal and binary units, automatic
  highest-fitting quality selection for lossy formats, and strict refusal to
  emit an oversized lossless output.
- Repeatable `--redact` rectangles for replacing sensitive pixels in PNG
  exports, with automatic metadata stripping.
- Optional `--sha256` digest reporting for the final output files.

### Fixed

- Linux permissions tests now use a portable Python check. Compatibility
  tests use the selected Python interpreter on both macOS and Linux.

## [0.1.0] - 2026-07-20

### Added

- Local-only conversion for JPEG, PNG, WebP, AVIF, HEIC/HEIF, TIFF, GIF, BMP,
  and ICO images.
- Optional removal of EXIF, GPS, XMP, IPTC, comments, color profiles, and other
  nonessential metadata.
- Pixel-safe orientation handling when metadata is stripped.
- Batch conversion, output quality, transparent-background, and safe overwrite
  controls.
- Predictable multi-frame handling: preserve sequences for GIF, WebP, and TIFF;
  otherwise convert the first frame or page.
- Private temporary storage, mode-0600 outputs, and atomic output placement.
- ImageMagick 6/7 compatibility on macOS and Linux.
- Homebrew tap formula generation and tagged-release automation.

[Unreleased]: https://github.com/grandAdmiralThrawn777/imgconvert/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/grandAdmiralThrawn777/imgconvert/releases/tag/v0.2.0
[0.1.0]: https://github.com/grandAdmiralThrawn777/imgconvert/releases/tag/v0.1.0
