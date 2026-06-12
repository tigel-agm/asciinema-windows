# frozen_string_literal: true

$VERBOSE = nil

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "asciinema_win"
require "minitest/autorun"
require "tempfile"
require "tmpdir"

class TestAsciicast < Minitest::Test
  def setup
    @tmpdir = Dir.mktmpdir("asciinema_test")
  end

  def teardown
    FileUtils.rm_rf(@tmpdir)
  end

  # ─── Header ───────────────────────────────────────────────────────────

  def test_header_required_fields
    header = AsciinemaWin::Asciicast::Header.new(width: 80, height: 24)
    assert_equal 80, header.width
    assert_equal 24, header.height
    assert_equal 2, header.version
  end

  def test_header_optional_fields
    header = AsciinemaWin::Asciicast::Header.new(
      width: 120, height: 40,
      title: "Test Recording",
      command: "dir /s",
      idle_time_limit: 3.0,
      env: { "SHELL" => "cmd.exe" }
    )
    assert_equal "Test Recording", header.title
    assert_equal "dir /s", header.command
    assert_in_delta 3.0, header.idle_time_limit
    assert_equal "cmd.exe", header.env["SHELL"]
  end

  def test_header_to_json_roundtrip
    require "json"
    header = AsciinemaWin::Asciicast::Header.new(
      width: 80, height: 24,
      title: "Roundtrip Test",
      idle_time_limit: 2.5
    )
    json_str = header.to_json
    parsed = JSON.parse(json_str)

    assert_equal 80, parsed["width"]
    assert_equal 24, parsed["height"]
    assert_equal "Roundtrip Test", parsed["title"]
    assert_in_delta 2.5, parsed["idle_time_limit"]
  end

  def test_header_default_timestamp
    header = AsciinemaWin::Asciicast::Header.new(width: 80, height: 24)
    assert_kind_of Integer, header.timestamp
    assert_operator header.timestamp, :>, 0
  end

  # ─── Event ────────────────────────────────────────────────────────────

  def test_event_output
    event = AsciinemaWin::Asciicast::Event.new(1.5, "o", "hello world")
    assert_in_delta 1.5, event.time
    assert_equal "o", event.type
    assert_equal "hello world", event.data
    assert event.output?
  end

  def test_event_input
    event = AsciinemaWin::Asciicast::Event.new(2.0, "i", "ls\r")
    assert event.input?
    refute event.output?
  end

  def test_event_to_json
    require "json"
    event = AsciinemaWin::Asciicast::Event.new(3.14159, "o", "test\n")
    json_str = event.to_json
    parsed = JSON.parse(json_str)

    assert_kind_of Array, parsed
    assert_equal 3, parsed.length
    assert_in_delta 3.14159, parsed[0]
    assert_equal "o", parsed[1]
    assert_equal "test\n", parsed[2]
  end

  def test_event_marker
    event = AsciinemaWin::Asciicast::Event.new(5.0, "m", "checkpoint")
    assert event.marker?
    refute event.output?
    refute event.input?
  end

  # ─── Writer + Reader Integration ──────────────────────────────────────

  def test_write_and_read_roundtrip
    cast_path = File.join(@tmpdir, "roundtrip.cast")

    # Write a recording
    AsciinemaWin::Asciicast.create(cast_path, width: 80, height: 24, title: "RT Test") do |writer|
      writer.write_output(0.0, "$ ")
      writer.write_output(0.5, "echo hello")
      writer.write_output(1.0, "\nhello\n")
      writer.write_output(1.5, "$ ")
    end

    # Read it back
    AsciinemaWin::Asciicast.load(cast_path) do |reader|
      assert_equal 80, reader.header.width
      assert_equal 24, reader.header.height
      assert_equal "RT Test", reader.header.title

      events = reader.each_event.to_a
      assert_equal 4, events.length
      assert_equal "$ ", events[0].data
      assert_equal "echo hello", events[1].data
      assert_equal "\nhello\n", events[2].data
      assert_in_delta 1.5, events[3].time
    end
  end

  def test_load_auto_closes_file
    cast_path = File.join(@tmpdir, "close_test.cast")
    AsciinemaWin::Asciicast.create(cast_path, width: 80, height: 24) do |writer|
      writer.write_output(0.0, "test")
    end

    reader = nil
    AsciinemaWin::Asciicast.load(cast_path) do |r|
      reader = r
      refute reader.closed?
    end
    assert reader.closed?
  end

  def test_load_without_block_returns_reader
    cast_path = File.join(@tmpdir, "no_block.cast")
    AsciinemaWin::Asciicast.create(cast_path, width: 80, height: 24) do |writer|
      writer.write_output(0.0, "test")
    end

    reader = AsciinemaWin::Asciicast.load(cast_path)
    begin
      assert_kind_of AsciinemaWin::Asciicast::Reader, reader
      refute reader.closed?

      events = reader.each_event.to_a
      assert_equal 1, events.length
    ensure
      reader.close
    end
    assert reader.closed?
  end

  def test_unicode_data_roundtrip
    cast_path = File.join(@tmpdir, "unicode.cast")

    AsciinemaWin::Asciicast.create(cast_path, width: 80, height: 24) do |writer|
      writer.write_output(0.0, "Hello 世界 🌍 → ←")
      writer.write_output(0.5, "日本語テスト")
    end

    AsciinemaWin::Asciicast.load(cast_path) do |reader|
      events = reader.each_event.to_a
      assert_equal 2, events.length
      assert_equal "Hello 世界 🌍 → ←", events[0].data
      assert_equal "日本語テスト", events[1].data
    end
  end

  def test_empty_recording
    cast_path = File.join(@tmpdir, "empty.cast")
    AsciinemaWin::Asciicast.create(cast_path, width: 80, height: 24) do |_writer|
      # No events
    end

    AsciinemaWin::Asciicast.load(cast_path) do |reader|
      events = reader.each_event.to_a
      assert_empty events
    end
  end

  def test_reader_info
    cast_path = File.join(@tmpdir, "info.cast")
    AsciinemaWin::Asciicast.create(cast_path, width: 100, height: 30, title: "Info Test") do |writer|
      writer.write_output(0.0, "start")
      writer.write_output(5.0, "end")
    end

    info = AsciinemaWin::Asciicast::Reader.info(cast_path)
    assert_equal 100, info[:width]
    assert_equal 30, info[:height]
    assert_equal "Info Test", info[:title]
    assert_in_delta 5.0, info[:duration]
    assert_equal 2, info[:event_count]
  end

  # ─── Marker Events ───────────────────────────────────────────────────

  def test_marker_roundtrip
    cast_path = File.join(@tmpdir, "markers.cast")

    AsciinemaWin::Asciicast.create(cast_path, width: 80, height: 24) do |writer|
      writer.write_output(0.0, "before marker")
      writer.write_marker(1.0, "checkpoint-1")
      writer.write_output(2.0, "after marker")
    end

    AsciinemaWin::Asciicast.load(cast_path) do |reader|
      events = reader.each_event.to_a
      assert_equal 3, events.length
      assert events[1].marker?
      assert_equal "checkpoint-1", events[1].data
    end
  end
end
