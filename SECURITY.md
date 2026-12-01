# Security model

`imgconvert` is designed for converting sensitive raster images without an
upload or network request.

## What it guarantees

- The program contains no networking or telemetry code and uses only Python's
  standard library plus a local ImageMagick executable.
- Inputs must be local regular files. URLs, stdin, devices, and ImageMagick
  pseudo-protocols are rejected.
- Input and output decoder names are selected from a fixed raster-only
  allowlist and passed to ImageMagick explicitly.
- ImageMagick scratch files are placed in a mode-0700 temporary directory and
  removed after conversion.
- Output is written to a private temporary file and moved into place only after
  successful conversion. Output permissions default to mode 0600.
- `--strip-metadata` removes profiles and comments (including EXIF, XMP, and
  IPTC). PNG output additionally excludes optional chunks.
- `--redact` replaces the pixels in each selected rectangle with opaque black
  and strips metadata from the PNG export.
- `--sha256` reports a digest of the exact encoded bytes selected for output.

## Boundaries and limitations

- Homebrew must use the network when it initially downloads this package and
  ImageMagick. Image conversion itself does not.
- ImageMagick is an external dependency. Keep it updated because image decoders
  process untrusted binary data.
- Large conversions may write pixel data to the private temporary directory.
  Files are deleted, not cryptographically erased. Use full-disk encryption if
  recovery from the storage medium is in your threat model.
- Metadata required to decode pixels can influence the newly encoded pixels.
  `--strip-metadata` removes nonessential metadata from the final file; it does
  not undo visual information already present in the image (such as a visible
  name, location, or watermark).
- Some structural format fields are required for a valid image and are not
  private metadata.
- Redaction covers the specified regions of the exported first frame or page.
  Inspect the export before sharing. The source file still contains its
  original pixels and metadata.

## Reporting a vulnerability

Do not include sensitive images in a public issue. Use GitHub's private
vulnerability reporting feature when it is enabled for the repository. If it is
not enabled, contact the maintainer privately before sharing reproduction data.
