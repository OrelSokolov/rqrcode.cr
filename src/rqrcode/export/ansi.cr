# Порт rqrcode/export/ansi.rb

module RQRCode
  module Export
    module ANSI
      # Returns a string of the QR code as
      # characters writen with ANSI background set.
      #
      # Options:
      # light: Foreground ("\033[47m")
      # dark: Background ANSI code. ("\033[40m")
      # fill_character: The written character. ('  ')
      # quiet_zone_size: (4)
      #
      def as_ansi(light : String = "\033[47m", dark : String = "\033[40m",
                  fill_character : String = "  ", quiet_zone_size : Int32 = 4)
        normal = "\033[m\n"
        output = [] of String

        @qrcode.modules.each_index do |c|
          # start row with quiet zone
          row = light + fill_character * quiet_zone_size
          previous_dark = false

          @qrcode.modules.each_index do |r|
            if @qrcode.checked?(c, r)
              if previous_dark != true
                row += dark
                previous_dark = true
              end
            elsif previous_dark != false
              # light
              row += light
              previous_dark = false
            end

            row += fill_character
          end

          # add quiet zone
          if previous_dark != false
            row += light
          end
          row += fill_character * quiet_zone_size

          # always end with reset and newline
          row += normal

          output << row
        end

        # count the row width so we can add quiet zone rows
        width = scan_count(output.first, fill_character)

        quiet_row = light + fill_character * width + normal
        quiet_rows = quiet_row * quiet_zone_size

        quiet_rows + output.join + quiet_rows
      end

      # Ruby String#scan(needle).length — число неперекрывающихся вхождений
      private def scan_count(haystack, needle)
        count = 0
        i = haystack.index(needle)
        while i
          count += 1
          i = haystack.index(needle, i + needle.size)
        end
        count
      end
    end
  end

  class QRCode
    include Export::ANSI
  end
end
