# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.2] - 2026-05-29

Hardening release. Fixes a number of correctness and packaging issues found in
an audit of the 1.0.1 code.

### Fixed — rendering pipeline (the public API now actually works)
- `Console#print` / `Rich.print` now render markup and Rich renderables. Strings
  with markup (`"[bold red]Hi[/]"`) are parsed and styled instead of having tags
  stripped, and renderable objects (Table, Panel, Tree, Syntax, Markdown, …) are
  rendered via their `to_segments`/`render` protocol instead of printing
  `#<Rich::Class:0x…>`.
- `Console#print_json(data:)` no longer raises `NoMethodError`: stdlib JSON is
  now referenced as `::JSON` (it was shadowed by `Rich::JSON`).
- `Cells.cell_len` now measures display width by character on all platforms.
  Previously it returned UTF-8 **byte** length on legacy Windows consoles, which
  corrupted alignment for any non-ASCII text and box-drawing characters.

### Fixed — crashes (`String#* negative`)
- `Table#render` no longer crashes when the title/caption is wider than the
  table; titles are centered correctly (accounting for surrounding spaces) and
  fills are clamped non-negative.
- `Panel#render` no longer crashes at very small widths or with near-full-width
  left/right-aligned titles; the title/subtitle edge always spans the full body
  width.
- Table cells with `overflow: :fold` (or any non-ellipsis mode) and per-column
  `overflow` are now honored per column and truncated so padding cannot go
  negative.

### Fixed — text & styling
- `Text#wrap` no longer drops style spans when hard-breaking a long word or
  wrapping to a new line.
- `Text#dup` now preserves `justify`, `overflow`, `no_wrap`, and `end_str`.
- `Style#+` no longer discards meta-only styles (`blank?` now considers `meta`).
- Markup closing tags now match by name (`[/red]`), consistent with `validate`.

### Fixed — markdown / syntax / json
- Markdown italics no longer fire inside `snake_case` identifiers; inline code
  spans are protected so emphasis markers inside backticks stay literal.
- Ordered lists track a per-indent counter (nested lists restart) and honor an
  author-specified starting number.
- Syntax highlighters: `/` is only treated as a regex literal when a real
  closing `/` exists, so ordinary division is no longer swallowed.
- String tokenizers (`json.rb`, `syntax.rb`) handle an escaped backslash before
  the closing quote correctly.

### Fixed — Windows / cross-platform
- `WriteConsoleW` is passed the UTF-16 code-unit count (not the code-point
  count), so non-BMP characters (emoji) are no longer truncated.
- ANSI is no longer emitted to non-TTY output; `NO_COLOR` and `FORCE_COLOR` are
  honored, as is `TERM=dumb`.
- Legacy-Windows color now down-maps 8-bit/truecolor to a visible 0–15 index
  instead of black-on-black.
- `GetStdHandle` results are validated (NULL/INVALID_HANDLE_VALUE → nil),
  `GetLastError` is bound, and ANSI is enabled lazily by the Console rather than
  as an import-time side effect.
- Terminal-size detection decouples `COLUMNS`/`LINES` and adds an `stty` fallback.

### Fixed — misc correctness
- `ProgressStyle::ARROW` is now an 8-frame array (it was a single element and
  never animated).
- `Cells.set_cell_size` overrides are now honored by `char_width`.

### Performance
- `Cells.char_width` has an ASCII fast path; `Style#render` memoizes per
  color-system; hot width-measurement paths use the cached `cell_len`.

### Packaging / docs
- Added a `Rakefile` (`rake test` / `rake build`).
- Removed the unused `rbs` development dependency.
- Shipped `docs/` and `CHANGELOG.md` in the gem; added changelog/bug-tracker/
  documentation metadata URIs.
- README/docs corrected (Ruby version, source-install commands, JSON example,
  `[u]` shorthand now works).
