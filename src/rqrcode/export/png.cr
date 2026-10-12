# Порт rqrcode/export/png.rb
#
# Отличие от оригинала: вместо chunky_png — встроенный мини-PNG (класс
# RQRCode::Export::PNG::Image) без внешних зависимостей. Файл пишется как
# grayscale 8-bit (chunky_png пишет 1-bit), пиксельная геометрия и API
# (new/[]=/save/resize/width/height) воспроизведены 1:1. Опции
# color_mode/bit_depth/interlace/compression принимаются, но игнорируются.

require "compress/zlib"

module RQRCode
  module Export
    module PNG
      # Мини-замена ChunkyPNG::Color: разбор цвета из String/Symbol/Array.
      module Color
        def self.parse(color : String | Symbol | Array(Int32)) : UInt32
          case color
          when Symbol, String
            s = color.to_s
            case s
            when "black" then rgba(0, 0, 0, 255)
            when "white" then rgba(255, 255, 255, 255)
            else
              hex = s.lchop?("#").not_nil!
              case hex.size
              when 3
                r, g, b = hex.chars.map { |c| c.to_i(16) * 17 }
                rgba(r, g, b, 255)
              when 6
                rgba(hex[0, 2].to_i(16), hex[2, 2].to_i(16), hex[4, 2].to_i(16), 255)
              else
                raise RQRCodeCore::QRCodeArgumentError.new("Unknown color: #{color}")
              end
            end
          else
            case color.size
            when 4 then rgba(color[0], color[1], color[2], color[3])
            else        rgba(color[0], color[1], color[2], 255)
            end
          end
        end

        def self.rgba(r, g, b, a)
          ((r << 24) | (g << 16) | (b << 8) | a).to_u32!
        end

        def self.r(pixel)
          (pixel >> 24) & 0xff
        end

        def self.g(pixel)
          (pixel >> 16) & 0xff
        end

        def self.b(pixel)
          (pixel >> 8) & 0xff
        end

        # ITU-R 601, как ChunkyPNG::Color.to_grayscale
        def self.grayscale(pixel)
          ((r(pixel) * 0.299) + (g(pixel) * 0.587) + (b(pixel) * 0.114)).round.to_i
        end
      end

      # Мини-замена ChunkyPNG::Image: RGBA-канва + PNG-энкодер (grayscale 8-bit).
      class Image
        getter width : Int32
        getter height : Int32

        def initialize(@width : Int32, @height : Int32, background : UInt32 = 0xffffffff_u32)
          @pixels = Array(UInt32).new(@width * @height, background)
        end

        def [](x, y)
          @pixels[y * @width + x]
        end

        def []=(x, y, color)
          @pixels[y * @width + x] = color
        end

        # ChunkyPNG#resize — nearest neighbor (resample_nearest_neighbor):
        # Bresenham-подход с накоплением дробной ошибки (steps/steps_residues)
        def resize(new_width : Int32, new_height : Int32) : Image
          source = self
          target = Image.new(new_width, new_height)
          steps_x = Image.steps(@width, new_width)
          steps_y = Image.steps(@height, new_height)
          y = 0
          while y < new_height
            x = 0
            while x < new_width
              target[x, y] = source[steps_x[x], steps_y[y]]
              x += 1
            end
            y += 1
          end
          target
        end

        def self.steps_residues(width, new_width)
          # This works by accumulating the fractional error and
          # overflowing when necessary.
          #
          # We use mixed number arithmetic with a denominator of
          # 2 * new_width
          base_step = width // new_width
          err_step = (width % new_width) << 1
          denominator = new_width << 1

          # Initial pixel
          index = (width - new_width) // denominator
          err = (width - new_width) % denominator

          indicies = Array(Int32).new(new_width, 0)
          residues = Array(Int32).new(new_width, 0)

          (1..new_width).each do |i|
            indicies[i - 1] = index
            residues[i - 1] = (255.0 * err / denominator).round.to_i

            index += base_step
            err += err_step
            if err >= denominator
              index += 1
              err -= denominator
            end
          end

          {indicies, residues}
        end

        def self.steps(width, new_width)
          indicies, residues = steps_residues(width, new_width)

          (1..new_width).each do |i|
            indicies[i - 1] = indicies[i - 1] + ((residues[i - 1] + 127) // 255)
          end

          indicies
        end

        # PNG-байты (grayscale 8-bit, color type 0)
        def to_blob : String
          bytes = IO::Memory.new

          # signature
          bytes.write Bytes[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]

          # IHDR: width, height, bit depth 8, color type 0, deflate, adaptive, no interlace
          ihdr = IO::Memory.new
          ihdr.write_bytes @width.to_u32!, IO::ByteFormat::BigEndian
          ihdr.write_bytes @height.to_u32!, IO::ByteFormat::BigEndian
          ihdr.write Bytes[8, 0, 0, 0, 0]
          write_chunk bytes, "IHDR", ihdr.to_slice

          # IDAT: filter 0 на каждую строку
          raw = IO::Memory.new
          (0...@height).each do |y|
            raw.write_byte 0
            (0...@width).each do |x|
              raw.write_byte Color.grayscale(self[x, y]).to_u8!
            end
          end
          deflated = IO::Memory.new
          Compress::Zlib::Writer.open(deflated) { |w| w.write raw.to_slice }
          write_chunk bytes, "IDAT", deflated.to_slice

          write_chunk bytes, "IEND"

          bytes.to_s
        end

        def to_s : String
          to_blob
        end

        def save(path : String, _constraints = {} of String => String) : Image
          File.write(path, to_blob)
          self
        end

        private def write_chunk(io, kind : String, data : Bytes = Bytes.empty)
          io.write_bytes data.size.to_u32!, IO::ByteFormat::BigEndian
          io.write kind.to_slice
          io.write data
          io.write_bytes CRC32.combine(kind.to_slice, data).to_u32!, IO::ByteFormat::BigEndian
        end
      end

      module CRC32
        TABLE = begin
          table = Array(UInt32).new(256, 0)
          (0...256).each do |n|
            c = n.to_u32!
            8.times do
              c = (c & 1 == 1) ? 0xedb88320_u32 ^ (c >> 1) : (c >> 1)
            end
            table[n] = c
          end
          table
        end

        def self.combine(*parts : Bytes) : UInt32
          crc = 0xffffffff_u32
          parts.each do |part|
            part.each do |byte|
              crc = TABLE[(crc ^ byte) & 0xff] ^ (crc >> 8)
            end
          end
          crc ^ 0xffffffff_u32
        end
      end

      # Render the PNG from the QR Code.
      #
      # Options:
      # fill  - Background color ("white" default), hex string или [r,g,b]/[r,g,b,a]
      # color - Foreground color ("black" default), формат тот же
      #
      # When option :file is supplied the file is written with the given path
      # (color_mode/bit_depth/interlace/compression принимаются, но игнорируются).
      #
      # There are two sizing algorithms.
      #
      # - Original that can result in blurry and hard to scan images
      # - Google's Chart API inspired sizing that resizes the module size to fit within the given image size.
      #
      # The Googleis one will be used when no options are given or when the new size option is used.
      #
      # *Google*
      # size            - Total size of PNG in pixels. The module size is calculated so it fits.
      #                   (defaults to 120)
      # border_modules  - Width of white border around in modules.
      #                   (defaults to 4).
      #
      #  -- DONT USE border_modules OPTION UNLESS YOU KNOW ABOUT THE QUIET ZONE NEEDS OF QR CODES --
      #
      # *Original*
      # module_px_size  - Image size, in pixels.
      # border          - Border thickness, in pixels
      #
      # It first creates an image where 1px = 1 module, then resizes.
      # Defaults to 120x120 pixels, customizable by option.
      #
      def as_png(**options) : Image
        default_img_options = {
          bit_depth:         1,
          border_modules:    4,
          color_mode:        0, # grayscale
          color:             "black",
          file:              false,
          fill:              "white",
          module_px_size:    6,
          resize_exactly_to: false,
          resize_gte_to:     false,
          size:              120,
        }
        googleis = options.size == 0 || !options[:size]?.nil?
        options = default_img_options.merge(options)
        fill = Color.parse(options[:fill])
        color = Color.parse(options[:color])
        output_file = options[:file]
        module_px_size = 0
        border_px = 0
        png : Image

        if googleis
          total_image_size = options[:size].as(Int32)
          border_modules = options[:border_modules].as(Int32)

          module_px_size = (total_image_size.to_f / (@qrcode.module_count + 2 * border_modules).to_f).floor.to_i

          img_size = module_px_size * @qrcode.module_count

          remaining = total_image_size - img_size
          border_px = (remaining / 2.0).floor.to_i

          png = Image.new(total_image_size, total_image_size, fill)
        else
          border = options[:border_modules].as(Int32)
          total_border = border * 2
          resize_gte_to = options[:resize_gte_to]
          module_px_size = if resize_gte_to.is_a?(Number)
            (resize_gte_to.to_f / (@qrcode.module_count + total_border).to_f).ceil.to_i
          else
            options[:module_px_size].as(Int32)
          end
          border_px = border * module_px_size
          total_border_px = border_px * 2
          resize_to = options[:resize_exactly_to]

          img_size = module_px_size * @qrcode.module_count
          total_img_size = img_size + total_border_px

          png = Image.new(total_img_size, total_img_size, fill)
        end

        @qrcode.modules.each_index do |x|
          @qrcode.modules.each_index do |y|
            if @qrcode.checked?(x, y)
              (0...module_px_size).each do |i|
                (0...module_px_size).each do |j|
                  png[(y * module_px_size) + border_px + j, (x * module_px_size) + border_px + i] = color
                end
              end
            end
          end
        end

        if !googleis && resize_to.is_a?(Number)
          png = png.resize(resize_to.to_i, resize_to.to_i)
        end

        if output_file.is_a?(String) || output_file.is_a?(Path)
          constraints = {
            color_mode: options[:color_mode],
            bit_depth:  options[:bit_depth],
          }
          png.save(output_file.to_s, constraints)
        end

        png
      end
    end
  end

  class QRCode
    include Export::PNG
  end
end

require "compress/zlib"
