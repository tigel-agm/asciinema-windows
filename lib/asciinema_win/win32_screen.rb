# frozen_string_literal: true

require "fiddle"
require "fiddle/import"

module AsciinemaWin
  # Reads the live contents (characters + attributes) of the Windows console
  # screen buffer, for the recorder's frame-capture loop.
  #
  # This intentionally lives in asciinema_win rather than in the vendored Rich
  # library: it is a recording concern, not a text-formatting one, and keeping
  # it here means re-vendoring an updated Rich can never silently drop it (which
  # is exactly how recording broke before). For the handle and buffer geometry
  # it reuses the public Rich::Win32Console helpers; it only binds the two
  # cell-reading functions Rich does not expose.
  #
  # @see ScreenBuffer.from_win32_data for the consumer of {.capture}'s output.
  module Win32Screen
    extend Fiddle::Importer

    if Gem.win_platform?
      dlload "kernel32.dll"

      # BOOL ReadConsoleOutputCharacterW(HANDLE, LPWSTR lpCharacter,
      #   DWORD nLength, COORD dwReadCoord, LPDWORD lpNumberOfCharsRead)
      # COORD (two SHORTs) is marshalled by value as a packed DWORD, the same
      # convention Rich::Win32Console uses for SetConsoleCursorPosition.
      extern "int ReadConsoleOutputCharacterW(void*, void*, unsigned long, unsigned long, unsigned long*)"

      # BOOL ReadConsoleOutputAttribute(HANDLE, LPWORD lpAttribute,
      #   DWORD nLength, COORD dwReadCoord, LPDWORD lpNumberOfAttrsRead)
      extern "int ReadConsoleOutputAttribute(void*, void*, unsigned long, unsigned long, unsigned long*)"
    end

    class << self
      # Capture the visible region of the console screen buffer.
      #
      # @return [Hash, nil] A snapshot in the shape ScreenBuffer expects, or nil
      #   if not on Windows / the console is unavailable. Shape:
      #   {
      #     width:, height:, cursor_x:, cursor_y:,
      #     lines: [ { chars: String, attributes: Array<Integer> }, ... ]
      #   }
      def capture
        return nil unless Gem.win_platform?

        handle = Rich::Win32Console.stdout_handle
        return nil unless handle

        info = Rich::Win32Console.get_screen_buffer_info(handle)
        return nil unless info

        win = info[:window]
        left = win[:left]
        top = win[:top]
        width = win[:right] - left + 1
        height = win[:bottom] - top + 1
        return nil if width <= 0 || height <= 0

        lines = Array.new(height) do |row|
          read_line(handle, left, top + row, width)
        end

        cursor = info[:cursor_position]
        {
          width: width,
          height: height,
          cursor_x: [cursor[:x] - left, 0].max,
          cursor_y: [cursor[:y] - top, 0].max,
          lines: lines
        }
      end

      private

      # Read one row of cells (characters and attributes) starting at (x, y).
      #
      # @return [Hash] { chars: String (UTF-8, length == width), attributes: Array<Integer> }
      def read_line(handle, x, y, width)
        # COORD packed as DWORD: low word = X, high word = Y.
        coord = ((y & 0xFFFF) << 16) | (x & 0xFFFF)

        {
          chars: read_characters(handle, coord, width),
          attributes: read_attributes(handle, coord, width)
        }
      end

      # @return [String] +width+ characters as UTF-8 (one WCHAR per cell).
      def read_characters(handle, coord, width)
        buf = Fiddle::Pointer.malloc(width * 2, Fiddle::RUBY_FREE)
        read = Fiddle::Pointer.malloc(Fiddle::SIZEOF_LONG, Fiddle::RUBY_FREE)

        ok = ReadConsoleOutputCharacterW(handle, buf, width, coord, read)
        return " " * width if ok == 0

        count = read[0, Fiddle::SIZEOF_LONG].unpack1("L")
        bytes = buf[0, count * 2].dup
        bytes.force_encoding("UTF-16LE")
              .encode("UTF-8", invalid: :replace, undef: :replace, replace: " ")
              .ljust(width)
      end

      # @return [Array<Integer>] +width+ raw Windows attribute words.
      def read_attributes(handle, coord, width)
        buf = Fiddle::Pointer.malloc(width * 2, Fiddle::RUBY_FREE)
        read = Fiddle::Pointer.malloc(Fiddle::SIZEOF_LONG, Fiddle::RUBY_FREE)

        ok = ReadConsoleOutputAttribute(handle, buf, width, coord, read)
        return Array.new(width, 0) if ok == 0

        count = read[0, Fiddle::SIZEOF_LONG].unpack1("L")
        attrs = buf[0, count * 2].unpack("S*")
        attrs.fill(0, attrs.length, width - attrs.length) if attrs.length < width
        attrs
      end
    end
  end
end
