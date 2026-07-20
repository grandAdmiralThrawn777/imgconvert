# Third-party software

The `imgconvert` source archive does not contain Python, ImageMagick, or image
codec binaries. It invokes a separately installed ImageMagick executable and
uses only Python's standard library.

Runtime installations commonly include:

- Python, licensed under the Python Software Foundation License.
- ImageMagick, licensed under the ImageMagick License, an Apache-2.0-derived
  license.
- Image codec libraries selected by the ImageMagick distributor.

Homebrew and operating-system package managers install these as separate
dependencies and provide their respective license materials. Anyone creating a
standalone bundle that includes these binaries must review the exact build's
dependency licenses and ship the required notices and license texts. In
particular, HEIC/HEIF support may introduce LGPL-licensed codec libraries.
