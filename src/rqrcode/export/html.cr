# Порт rqrcode/export/html.rb

module RQRCode
  module Export
    module HTML
      # Use this module to HTML-ify the QR code if you just want the default HTML
      def as_html
        ["<table>", rows.as_html, "</table>"].join
      end

      private def rows
        Rows.new(@qrcode)
      end

      class Rows
        def initialize(@qr : RQRCodeCore::QRCode)
        end

        def as_html
          rows.map(&.as_html).join
        end

        def rows
          @qr.modules.each_with_index.map { |qr_module, row_index| Row.new(@qr, qr_module, row_index) }.to_a
        end
      end

      class Row
        def initialize(@qr : RQRCodeCore::QRCode, @qr_module : Array(Bool?), @row_index : Int32)
        end

        def as_html
          ["<tr>", cells.map(&.as_html).join, "</tr>"].join
        end

        def cells
          @qr.modules.each_with_index.map { |_qr_module, col_index| Cell.new(@qr, col_index, @row_index) }.to_a
        end
      end

      class Cell
        def initialize(@qr : RQRCodeCore::QRCode, @col_index : Int32, @row_index : Int32)
        end

        def as_html
          %(<td class="#{html_class}"></td>)
        end

        def html_class
          @qr.checked?(@row_index, @col_index) ? "black" : "white"
        end
      end
    end
  end

  class QRCode
    include Export::HTML
  end
end
