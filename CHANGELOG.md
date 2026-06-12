# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.1] - 2026-05-29

Repair release. Re-integrates the rebuilt Rich library and fixes the bugs that
left the gem unloadable and unable to record.

### Fixed — the gem loads and records again
- **Load failure.** `require_relative "rich"` pointed at a `lib/rich` that no
  longer existed, so `require "asciinema_win"` raised `LoadError`. The fixed
  Rich library is vendored back into `lib/` (`lib/rich.rb` + `lib/rich/**`), so
  the require resolves and the gem packages Rich again (zero runtime deps).
- **Recording was broken.** The capture loop called
  `Rich::Win32Console.capture_screen_buffer`, which the rebuilt Rich no longer
  provides. Console cell-reading now lives in `AsciinemaWin::Win32Screen`
  (binding `ReadConsoleOutputCharacterW` + `ReadConsoleOutputAttribute`), so it
  is owned by the recorder and can never be dropped again when Rich is
  re-vendored. Output matches the previously-working implementation, with added
  UTF-16→UTF-8 hardening and non-negative cursor/width clamping.

### Fixed — correctness
- Interactive recording control keys did nothing on Windows: the loop used
  cooked `$stdin.ready?`/`getc` and treated Ctrl+D as EOF (Unix behavior), but
  the Windows console is line-buffered and Ctrl+D is not EOF. Keys are now read
  one keystroke at a time with `IO#getch` (raw mode), so **Ctrl+D** (stop) and
  **Ctrl+M/Enter** (marker) work; Ctrl+C/Ctrl+Z also stop cleanly. Markers now
  print an immediate on-screen confirmation (they were previously written
  silently, which read as "the key does nothing").
- `Asciicast.load` opened a file but had no block form and leaked the handle;
  it now accepts a block (yields the reader, auto-closes) and `Reader` gained
  `#close`/`#closed?`. A malformed header no longer leaks the open file.
- `AsciinemaWin.cat` emitted screen-control escapes (`\e[2J\e[H\e[?25l`) because
  it used the timing `Player`; it now uses `RawPlayer`, so piping a `.cast`
  yields clean output (consistent with the `cat` CLI command).
- `Export.ffmpeg_available?` now uses array-form `system` (no shell): paths with
  spaces work and `FFMPEG_PATH` cannot be used for shell injection.

### Fixed — vendored Rich rendering
- `Rich::Tree` printed label markup literally (`[blue]lib/[/]` instead of a blue
  `lib/`). Labels are now parsed through `Markup.parse` with the node style as
  the base, so tree labels render with color like every other component. Fixed
  in both the vendored copy and the upstream `rich-ruby` source (+ a regression
  test) so re-vendoring keeps the fix. This regression was caught by
  regenerating the demo GIF.
- `examples/rich_ruby_demo.rb` no longer crashes when `get_size` returns nil
  (no attached console); it falls back to 100×40.

### Changed — tests, packaging, docs
- Regenerated `rich_demo.gif` from the current renderer (Panel, Table, Tree,
  Syntax, Progress, and color palette all render correctly).
- Removed eight stale copies of Rich's own test files from `test/`; repurposed
  `test_helper` for asciinema and added `ScreenBuffer`/`Win32Screen` integration
  tests. Suite: 56 runs, 204 assertions, green on Ruby 3.4.
- Gemspec: dropped the redundant `homepage_uri` metadata key and added a `#!`
  line to `exe/asciinema_win` (both silenced `gem build` warnings).
- Updated `docs/architecture.md` to reflect the `Win32Screen` split.

## [0.2.0] - 2025-12-27

### Added
- **FFmpeg Video Export**: Convert `.cast` recordings to GIF, MP4, and WebM
  - Pure Ruby PPM frame renderer with embedded 8x16 VGA bitmap font
  - 2-pass palette optimization for high-quality GIF output
  - H.264 encoding for MP4 (libx264, yuv420p, CRF 23)
  - VP9 encoding for WebM (libvpx-vp9, CRF 30)
- **New CLI Options**: `--fps`, `--theme`, `--scale` for video export
- **Video Export Test Suite**: `examples/video_export_test.rb` with comprehensive edge case testing

### Fixed
- **Rich::Tree markup rendering**: Labels with markup like `[blue]text[/]` now correctly parse to ANSI escape codes instead of rendering as literal text
- **Unicode characters in video export**: Added block elements (█ ░ ▒ ▓), box-drawing characters, and symbols (✓ ✗ ▶) to embedded font for proper progress bar and table rendering

### Changed
- Updated gemspec description with video export capabilities
- Updated README with video export documentation

### Dependencies
- FFmpeg required for video export (optional, native formats work without it)

## [0.1.0] - 2025-12-24

### Initial Release
- Native Windows terminal recording with Win32 Console APIs
- Asciicast v2 format support (compatible with asciinema.org)
- Export formats: HTML, SVG, Text, JSON
- 9 terminal themes (asciinema, dracula, monokai, nord, tokyo-night, etc.)
- Rich-Ruby integration for beautiful terminal formatting
- Speed adjustment and idle compression
- Recording concatenation
- Thumbnail generation
- Zero external dependencies for core functionality
