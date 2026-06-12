# frozen_string_literal: true

require_relative "test_helper"

# Tests for AsciinemaWin::ScreenBuffer and its integration with the data shape
# produced by AsciinemaWin::Win32Screen.capture.
class TestScreenBuffer < Minitest::Test
  include TestHelper

  SB = AsciinemaWin::ScreenBuffer

  def test_parse_windows_attributes_splits_fg_and_bg
    # 0x1F => fg = 0xF (white), bg = 0x1 (blue)
    fg, bg = SB.parse_windows_attributes(0x1F)
    assert_equal 0x0F, fg
    assert_equal 0x01, bg
  end

  def test_cell_equality_ignores_raw_attributes
    a = SB::Cell.new(char: "x", foreground: 7, background: 0, attributes: 7)
    b = SB::Cell.new(char: "x", foreground: 7, background: 0, attributes: 99)
    assert_equal a, b, "cells equal on visible state regardless of raw attribute word"
    assert_equal a.hash, b.hash
  end

  def test_empty_cell_detection
    blank = SB::Cell.new(char: " ", foreground: 7, background: 0, attributes: 7)
    filled = SB::Cell.new(char: "x", foreground: 7, background: 0, attributes: 7)
    assert blank.empty?
    refute filled.empty?
  end

  # This is the contract between Win32Screen.capture and ScreenBuffer:
  # capture returns { width:, height:, cursor_x:, cursor_y:, lines: [{chars:, attributes:}] }.
  def test_from_win32_data_builds_grid
    data = {
      width: 3,
      height: 2,
      cursor_x: 1,
      cursor_y: 0,
      lines: [
        { chars: "abc", attributes: [0x07, 0x07, 0x1F] },
        { chars: "de ", attributes: [0x07, 0x07, 0x07] }
      ]
    }

    buf = SB.from_win32_data(data)

    assert_equal 3, buf.width
    assert_equal 2, buf.height
    assert_equal 1, buf.cursor_x
    assert_equal "a", buf.get_cell(0, 0).char
    assert_equal "c", buf.get_cell(0, 2).char
    # 0x1F => fg white(15), bg blue(1)
    assert_equal 15, buf.get_cell(0, 2).foreground
    assert_equal 1, buf.get_cell(0, 2).background
    assert_equal "abc\nde", buf.to_text
  end

  def test_from_win32_data_tolerates_short_lines
    data = {
      width: 5, height: 1, cursor_x: 0, cursor_y: 0,
      lines: [{ chars: "hi", attributes: [0x07, 0x07] }]
    }
    buf = SB.from_win32_data(data)
    assert_equal "h", buf.get_cell(0, 0).char
    assert_equal "i", buf.get_cell(0, 1).char
    # Remaining cells stay blank rather than raising.
    assert buf.get_cell(0, 4).empty?
  end

  def test_diff_against_nil_renders_full_screen
    data = { width: 2, height: 1, cursor_x: 0, cursor_y: 0,
             lines: [{ chars: "hi", attributes: [0x07, 0x07] }] }
    buf = SB.from_win32_data(data)
    out = buf.diff(nil)
    assert_includes out, "h"
    assert_includes out, "i"
    assert_has_ansi out
  end

  def test_diff_identical_buffers_is_minimal
    data = { width: 2, height: 1, cursor_x: 0, cursor_y: 0,
             lines: [{ chars: "hi", attributes: [0x07, 0x07] }] }
    a = SB.from_win32_data(data)
    b = SB.from_win32_data(data)
    out = a.diff(b)
    refute_includes out, "h"
    refute_includes out, "i"
  end

  def test_changed_detection
    base = { width: 2, height: 1, cursor_x: 0, cursor_y: 0,
             lines: [{ chars: "hi", attributes: [0x07, 0x07] }] }
    changed = { width: 2, height: 1, cursor_x: 0, cursor_y: 0,
                lines: [{ chars: "ho", attributes: [0x07, 0x07] }] }
    a = SB.from_win32_data(base)
    b = SB.from_win32_data(base)
    c = SB.from_win32_data(changed)
    refute a.changed?(b)
    assert a.changed?(c)
  end

  def test_capture_returns_nil_or_hash
    # On Windows with no real console (redirected stdout) capture returns nil;
    # with a console it returns the documented hash. Either is acceptable here.
    result = AsciinemaWin::Win32Screen.capture
    assert(result.nil? || result.is_a?(Hash))
    if result.is_a?(Hash)
      assert result.key?(:width)
      assert result.key?(:lines)
    end
  end
end
