# frozen_string_literal: true

require_relative "test_helper"
require "stringio"

# Regression tests locking in the fixes from the 2026-05 audit. Each test maps
# to a specific bug that previously shipped.
class TestAuditFixes < Minitest::Test
  include TestHelper

  # Render to a StringIO-backed console and return the written text.
  def output_of(**opts)
    io = StringIO.new
    console = Rich::Console.new(file: io, force_terminal: true, **opts)
    yield console
    io.string
  end

  # --- cell_len measures display cells, not UTF-8 bytes -----------------------
  def test_cell_len_uses_display_width_not_bytes
    assert_equal 2, Rich::Cells.cell_len("中")   # 3 bytes, 2 cells
    assert_equal 4, Rich::Cells.cell_len("Hi中") # was 5 (byte count)
    assert_equal 10, Rich::Cells.cell_len(Rich::Box::ROUNDED.top(10)) # was 30
  end

  # --- Console#print parses markup instead of stripping tags ------------------
  def test_print_parses_markup
    plain = strip_ansi(output_of { |c| c.print("[bold red]Hi[/]") })
    assert_includes plain, "Hi"
    refute_includes plain, "[/]"
    refute_includes plain, "bold red"
  end

  def test_markup_parse_renders_ansi
    assert_has_ansi Rich::Markup.parse("[bold red]Hi[/]").render
  end

  # --- Console#print renders renderables, not their inspect string ------------
  def test_print_renders_table_object
    out = output_of do |c|
      table = Rich::Table.new
      table.add_column("Name")
      table.add_row("Alice")
      c.print(table)
    end
    plain = strip_ansi(out)
    assert_includes plain, "Name"
    assert_includes plain, "Alice"
    refute_includes plain, "Rich::Table"
  end

  def test_print_renders_panel_object
    out = strip_ansi(output_of { |c| c.print(Rich::Panel.new("body")) })
    assert_includes out, "body"
    refute_includes out, "Rich::Panel"
  end

  # --- print_json no longer raises (::JSON shadowing) -------------------------
  def test_print_json_does_not_raise
    out = strip_ansi(output_of { |c| c.print_json(nil, data: { "a" => 1 }) })
    assert_includes out, '"a"'
    assert_includes out, "1"
  end

  # --- no negative String#* crashes on degenerate sizes -----------------------
  def test_table_title_wider_than_table_does_not_crash
    table = Rich::Table.new(title: "A very long title well beyond the table width")
    table.add_column("x")
    table.add_row("1")
    assert_kind_of String, table.render(max_width: 20)
  end

  def test_panel_tiny_width_does_not_crash
    assert_kind_of String, Rich::Panel.new("hi", width: 1).render
    assert_kind_of String, Rich::Panel.new("hi", width: 2).render
  end

  def test_panel_right_aligned_title_does_not_crash
    assert_kind_of String, Rich::Panel.new("body", title: "T", title_align: :right, width: 9).render
  end

  def test_panel_borders_are_uniform_width
    rendered = Rich::Panel.new("hello world", title: "Hi", width: 20).render
    widths = strip_ansi(rendered).split("\n").map { |l| Rich::Cells.cell_len(l) }
    assert_equal [20], widths.uniq
  end

  # --- Text#wrap preserves style spans ----------------------------------------
  def test_wrap_preserves_spans_on_new_line
    text = Rich::Text.new("hello wonderful world")
    text.stylize("bold", 6, 15) # "wonderful" — forces a wrap
    lines = text.wrap(8)
    assert(lines.any? { |line| line.spans.any? }, "wrapped lines should keep spans")
  end

  def test_text_dup_preserves_attributes
    dup = Rich::Text.new("x", justify: :center, overflow: :crop, no_wrap: true, end_str: "").dup
    assert_equal :center, dup.justify
    assert_equal :crop, dup.overflow
    assert_equal true, dup.no_wrap
    assert_equal "", dup.end
  end

  # --- markup closing tags match by name --------------------------------------
  def test_markup_close_by_name
    text = Rich::Markup.parse("[red][blue]X[/red]Y[/blue]")
    assert_equal "XY", text.plain
  end

  # --- ARROW spinner animates -------------------------------------------------
  def test_arrow_spinner_has_eight_frames
    assert_equal 8, Rich::ProgressStyle::ARROW.length
  end

  # --- markdown emphasis correctness ------------------------------------------
  def test_markdown_does_not_italicize_snake_case
    refute_includes Rich::Markdown.new("use some_var_name here").render, "\e[3m"
  end

  def test_markdown_real_italic_still_works
    assert_includes Rich::Markdown.new("this is *important* text").render, "\e[3m"
  end

  def test_markdown_inline_code_is_literal
    assert_includes strip_ansi(Rich::Markdown.new("run `a_b_c()` now").render), "a_b_c()"
  end

  # --- color/TTY gating -------------------------------------------------------
  def test_no_color_when_not_a_terminal
    assert Rich::Console.new(file: StringIO.new, force_terminal: false).no_color?
  end

  # --- legacy windows color maps to a visible index ---------------------------
  def test_truecolor_downgrades_to_windows_index
    index = Rich::Color.parse("#ff8800").downgrade(Rich::ColorSystem::WINDOWS).number
    assert index && index < 16, "expected a 0-15 windows index, got #{index.inspect}"
  end

  # --- style single-letter aliases --------------------------------------------
  def test_underline_alias
    assert Rich::Style.parse("u").underline?
    assert Rich::Style.parse("b").bold?
  end

  def test_color_named_token_not_treated_as_alias
    # "blue" must remain a color, not be split by the "b" alias
    style = Rich::Style.parse("blue")
    refute style.bold?
    refute_nil style.color
  end

  # --- set_cell_size override -------------------------------------------------
  def test_set_cell_size_override_is_honored
    Rich::Cells.set_cell_size("🦄", 5)
    assert_equal 5, Rich::Cells.cell_len("🦄")
  ensure
    Rich::Cells.set_cell_size("🦄", 2)
    Rich::Cells.clear_cache
  end

  # --- Style#+ keeps meta-only styles -----------------------------------------
  def test_style_plus_preserves_meta
    combined = Rich::Style.new(bold: true) + Rich::Style.from_meta({ key: "value" })
    assert_equal "value", combined.meta&.fetch(:key, nil)
  end

  # --- escaped backslash in JSON string tokenization --------------------------
  def test_json_escaped_backslash_tokenizes
    segments = Rich::JSON.highlight('{"p": "a\\\\"}')
    assert_includes strip_ansi(Rich::Segment.render(segments)), '"p"'
  end

  # --- Tree labels parse console markup instead of printing it literally ------
  def test_tree_label_markup_is_parsed
    tree = Rich::Tree.new("[bold yellow]root[/]")
    tree.add("[blue]child[/]")
    out = Rich::Segment.render(tree.to_segments)
    refute_includes out, "[blue]", "markup tags must not render literally"
    refute_includes out, "[/]"
    assert_match(/\e\[[\d;]*m/, out, "label markup should become ANSI")
    assert_includes strip_ansi(out), "child"
  end
end
