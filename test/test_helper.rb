# frozen_string_literal: true

# Suppress environment warnings (like io-nonblock extensions)
$VERBOSE = nil

# Test helper for AsciinemaWin.
# Sets up the load path and provides common utilities.

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "stringio"
require "asciinema_win"
require "minitest/autorun"

# Shared test utilities
module TestHelper
  ANSI_PATTERN = /\e\[[\d;?]*[A-Za-z]/

  # Capture stdout during block execution
  def capture_output
    original_stdout = $stdout
    $stdout = StringIO.new
    yield
    $stdout.string
  ensure
    $stdout = original_stdout
  end

  # Strip ANSI escape codes from a string for comparison
  def strip_ansi(str)
    str.gsub(ANSI_PATTERN, "")
  end

  # Assert that string contains ANSI escape codes
  def assert_has_ansi(str, msg = nil)
    assert_match(/\e\[[\d;]*m/, str, msg || "Expected string to contain ANSI codes")
  end

  # Assert that string does not contain ANSI escape codes
  def refute_has_ansi(str, msg = nil)
    refute_match(/\e\[[\d;]*m/, str, msg || "Expected string to not contain ANSI codes")
  end
end
