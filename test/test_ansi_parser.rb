# frozen_string_literal: true

$VERBOSE = nil

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "asciinema_win"
require "minitest/autorun"

class TestAnsiParser < Minitest::Test
  def parse(content, width: 80, height: 24)
    parser = AsciinemaWin::AnsiParser.new(width: width, height: height)
    parser.parse(content)
  end

  def extract_text(lines)
    lines.map { |line| line.chars.map(&:char).join.rstrip }.reject(&:empty?).join("\n")
  end

  # ─── Basic Text ──────────────────────────────────────────────────────

  def test_plain_text
    lines = parse("Hello, World!", width: 20, height: 5)
    assert_equal "Hello, World!", lines[0].chars[0..12].map(&:char).join
  end

  def test_empty_input
    lines = parse("", width: 10, height: 3)
    assert_equal 3, lines.length
    assert_equal 10, lines[0].chars.length
    # All spaces
    lines.each do |line|
      line.chars.each { |c| assert_equal " ", c.char }
    end
  end

  def test_newline_handling
    lines = parse("line1\nline2\nline3", width: 20, height: 5)
    assert_equal "line1", lines[0].chars[0..4].map(&:char).join
    assert_equal "line2", lines[1].chars[0..4].map(&:char).join
    assert_equal "line3", lines[2].chars[0..4].map(&:char).join
  end

  def test_carriage_return
    lines = parse("XXXXX\rHi", width: 10, height: 3)
    assert_equal "Hi", lines[0].chars[0..1].map(&:char).join
    assert_equal "XXX", lines[0].chars[2..4].map(&:char).join
  end

  def test_tab_handling
    lines = parse("a\tb", width: 20, height: 3)
    chars = lines[0].chars.map(&:char).join.rstrip
    assert_equal "a       b", chars
  end

  def test_backspace
    lines = parse("abc\b\bd", width: 10, height: 3)
    # After "abc", backspace twice puts cursor at position 1, then write "d"
    assert_equal "a", lines[0].chars[0].char
    assert_equal "d", lines[0].chars[1].char
    assert_equal "c", lines[0].chars[2].char
  end

  # ─── Line Wrapping ──────────────────────────────────────────────────

  def test_line_wrap
    # Write exactly width chars should wrap to next line
    lines = parse("A" * 5 + "B", width: 5, height: 3)
    assert_equal "AAAAA", lines[0].chars.map(&:char).join
    assert_equal "B", lines[1].chars[0].char
  end

  # ─── SGR Color Codes ────────────────────────────────────────────────

  def test_basic_foreground_color
    lines = parse("\e[31mRed\e[0m", width: 20, height: 3)
    assert_equal "R", lines[0].chars[0].char
    assert_equal 31, lines[0].chars[0].fg
    assert_equal "e", lines[0].chars[1].char
    assert_equal 31, lines[0].chars[1].fg
    assert_equal "d", lines[0].chars[2].char
    assert_equal 31, lines[0].chars[2].fg
  end

  def test_basic_background_color
    lines = parse("\e[44mBlue BG\e[0m", width: 20, height: 3)
    assert_equal 44, lines[0].chars[0].bg
  end

  def test_bold
    lines = parse("\e[1mBold\e[0m Normal", width: 20, height: 3)
    assert lines[0].chars[0].bold
    refute lines[0].chars[5].bold
  end

  def test_italic
    lines = parse("\e[3mItalic\e[0m", width: 20, height: 3)
    assert lines[0].chars[0].italic
  end

  def test_underline
    lines = parse("\e[4mUnder\e[0m", width: 20, height: 3)
    assert lines[0].chars[0].underline
  end

  def test_strikethrough
    lines = parse("\e[9mStrike\e[0m", width: 20, height: 3)
    assert lines[0].chars[0].strikethrough
  end

  def test_reset_clears_all_attributes
    lines = parse("\e[1;3;4;9;31;44mStyled\e[0mNormal", width: 20, height: 3)
    styled = lines[0].chars[0]
    assert styled.bold
    assert styled.italic
    assert styled.underline
    assert styled.strikethrough
    assert_equal 31, styled.fg
    assert_equal 44, styled.bg

    normal = lines[0].chars[6]
    refute normal.bold
    refute normal.italic
    refute normal.underline
    refute normal.strikethrough
    assert_nil normal.fg
    assert_nil normal.bg
  end

  def test_256_color_foreground
    lines = parse("\e[38;5;196mRed256\e[0m", width: 20, height: 3)
    assert_equal 196, lines[0].chars[0].fg
  end

  def test_256_color_background
    lines = parse("\e[48;5;27mBlue256BG\e[0m", width: 20, height: 3)
    assert_equal 27, lines[0].chars[0].bg
  end

  def test_truecolor_foreground
    lines = parse("\e[38;2;255;128;0mOrange\e[0m", width: 20, height: 3)
    assert_equal "#ff8000", lines[0].chars[0].fg
  end

  def test_truecolor_background
    lines = parse("\e[48;2;0;255;128mGreenBG\e[0m", width: 20, height: 3)
    assert_equal "#00ff80", lines[0].chars[0].bg
  end

  def test_bright_foreground_colors
    lines = parse("\e[91mBright Red\e[0m", width: 20, height: 3)
    assert_equal 91, lines[0].chars[0].fg
  end

  def test_bright_background_colors
    lines = parse("\e[105mBright Magenta BG\e[0m", width: 20, height: 3)
    assert_equal 105, lines[0].chars[0].bg
  end

  # ─── Cursor Movement ────────────────────────────────────────────────

  def test_cursor_position
    lines = parse("\e[3;5HX", width: 20, height: 5)
    assert_equal "X", lines[2].chars[4].char
  end

  def test_cursor_up
    lines = parse("\n\n\e[2AX", width: 10, height: 5)
    # Start at line 0, two newlines → line 2, cursor up 2 → line 0
    assert_equal "X", lines[0].chars[0].char
  end

  def test_cursor_down
    lines = parse("\e[3BX", width: 10, height: 5)
    assert_equal "X", lines[3].chars[0].char
  end

  def test_cursor_forward
    lines = parse("\e[5CX", width: 10, height: 5)
    assert_equal "X", lines[0].chars[5].char
  end

  def test_cursor_back
    lines = parse("ABCDE\e[3DX", width: 10, height: 5)
    assert_equal "X", lines[0].chars[2].char
  end

  def test_cursor_horizontal_absolute
    lines = parse("ABCDE\e[3GX", width: 10, height: 5)
    assert_equal "X", lines[0].chars[2].char
  end

  # ─── Erase Commands ────────────────────────────────────────────────

  def test_erase_to_end_of_line
    lines = parse("Hello World\e[6G\e[K", width: 20, height: 3)
    assert_equal "Hello", lines[0].chars[0..4].map(&:char).join
    assert_equal " ", lines[0].chars[5].char
    assert_equal " ", lines[0].chars[10].char
  end

  def test_erase_entire_display
    lines = parse("Test\n\e[2J", width: 10, height: 3)
    lines.each do |line|
      line.chars.each { |c| assert_equal " ", c.char }
    end
  end

  # ─── Scrolling ─────────────────────────────────────────────────────

  def test_scroll_on_overflow
    lines = parse("L1\nL2\nL3\nL4", width: 10, height: 3)
    # Only 3 lines fit, L1 should be scrolled off
    assert_equal "L2", lines[0].chars[0..1].map(&:char).join
    assert_equal "L3", lines[1].chars[0..1].map(&:char).join
    assert_equal "L4", lines[2].chars[0..1].map(&:char).join
  end

  # ─── StyledChar ────────────────────────────────────────────────────

  def test_styled_char_default_style
    lines = parse("A", width: 10, height: 3)
    assert lines[0].chars[0].default_style?
  end

  def test_styled_char_same_style
    lines = parse("\e[31mAB\e[0m", width: 10, height: 3)
    assert lines[0].chars[0].same_style?(lines[0].chars[1])
  end

  def test_styled_char_different_style
    lines = parse("\e[31mA\e[32mB\e[0m", width: 10, height: 3)
    refute lines[0].chars[0].same_style?(lines[0].chars[1])
  end
end
