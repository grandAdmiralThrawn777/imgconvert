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
  before encoding and strips metadata, including embedded EXIF thumbnails.
  Rectangles apply after auto-orientation to every exported frame.
- `--inspect-metadata` prints validated structural fields and metadata presence,
  never raw GPS or comment values. Inspection errors omit backend diagnostics
  that could contain private values.
- `--verify-metadata` checks the selected temporary output across all frames and
  refuses publication if recognized private properties or any profiles remain,
  or inspection fails. It requires stripping or redaction.
- `--random-name` uses 128 bits from Python's cryptographic random generator.
  Atomic hard links prevent overwriting a colliding name; retries are bounded.
- Conversion and inspection use explicit memory, map, disk, width, height, frame,
  and time limits. Each subprocess also has a wall-clock timeout.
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
- Metadata inspection and verification cover properties and profiles recognized
  by the installed ImageMagick. They do not detect steganography, every proprietary
  metadata field, trailing data, or visible identifying information. Profile
  presence is reported even when its properties cannot be decoded; verification
  rejects all remaining profiles, including unknown ones.
- Resource limits are defense in depth, not a decoder sandbox. ImageMagick's
  policy can impose stricter limits, and delegates may not honor all limits.
  The subprocess timeout is per invocation, not a total optimization/batch budget;
  it does not guarantee termination of independently spawned delegate processes.
- Redaction covers specified regions of every exported frame (or the first frame
  for formats that do not preserve sequences). Coalescing resolves animation
  frame offsets before drawing. Lossy encoding can alter black pixels around
  rectangle edges; prefer lossless PNG when exact pixels matter. Inspect all
  exported frames before sharing. Original files retain their pixels and metadata.
- Random filenames do not anonymize pixels, directories, filesystem timestamps,
  logs, or the source paths included in the CLI report. SHA-256 checks bytes; it
  does not prove authenticity, anonymity, or successful redaction.

## Reporting a vulnerability

Do not include sensitive images in a public issue. Use GitHub's private
vulnerability reporting feature when it is enabled for the repository. If it is
not enabled, contact the maintainer privately before sharing reproduction data.
