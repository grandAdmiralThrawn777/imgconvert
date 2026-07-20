# Contributing

Thank you for helping improve `imgconvert`.

## Development

The project requires Python 3.10 or newer. Unit tests use a local ImageMagick
test double and do not require ImageMagick to be installed.

```sh
make test
```

CI also runs strict Pyright analysis, Ruff, ShellCheck, and GitHub workflow
validation. The repository's `pyrightconfig.json` sets the supported Python
version and strict type-checking mode so Pylance and command-line Pyright agree.

Before opening a pull request:

1. Keep conversion local-only. Do not introduce telemetry, analytics, remote
   image sources, or automatic uploads.
2. Add or update tests for behavior changes.
3. Run `make test` on macOS or Linux.
4. Document user-visible changes in `CHANGELOG.md` under `Unreleased`.
5. Do not attach sensitive or proprietary images to an issue or pull request.

Unless explicitly stated otherwise, contributions intentionally submitted for
inclusion are licensed under Apache-2.0 as described in `LICENSE`.
