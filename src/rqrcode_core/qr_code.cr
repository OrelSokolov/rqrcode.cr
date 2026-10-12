# Порт rqrcode_core/qrcode/qr_code.rb

module RQRCodeCore
  # == Creation
  #
  # QRCode objects expect only one required constructor parameter
  # and optional named args. Here's a few examples:
  #
  #  qr = RQRCodeCore::QRCode.new("hello world")
  #  qr = RQRCodeCore::QRCode.new("hello world", size: 1, level: :m, mode: :alphanumeric)
  #
  class QRCode
    getter modules : Array(Array(Bool?))
    getter module_count : Int32
    getter version : Int32

    @error_correct_level : Int32
    @data : String | QRSegment | Array(QRSegment)
    @data_list : QRNumeric | QRAlphanumeric | QR8bitByte | QRMulti
    @data_cache : Array(Int32)? = nil
    @common_patterns : Array(Array(Bool?)) = [] of Array(Bool?)

    # Expects a string or array (for multi-segment encoding) to be parsed in, other args are optional
    #
    #   # data - the string, QRSegment or array of segments (or named tuples with data:/mode: keys)
    #   # size - the size (Int32) of the QR Code (defaults to smallest size needed to encode the data)
    #   # max_size - the max_size (Int32) of the QR Code (default RQRCodeCore::QRUtil.max_size)
    #   # level - the error correction level, can be:
    #      * Level :l 7%  of code can be restored
    #      * Level :m 15% of code can be restored
    #      * Level :q 25% of code can be restored
    #      * Level :h 30% of code can be restored (default :h)
    #   # mode - the mode of the QR Code (defaults to alphanumeric or byte_8bit, depending
    #     on the input data, only used when data is a string):
    #      * :number
    #      * :alphanumeric
    #      * :byte_8bit
    #      * :kanji
    #
    #   qr = RQRCodeCore::QRCode.new("hello world", size: 1, level: :m, mode: :alphanumeric)
    #   segment_qr = RQRCodeCore::QRCode.new(RQRCodeCore::QRSegment.new("foo"))
    #   multi_qr = RQRCodeCore::QRCode.new([{data: "foo", mode: :byte_8bit}, {data: "bar1", mode: :alphanumeric}])
    def initialize(data : String | QRSegment | Array(QRSegment) | Array(NamedTuple(data: String, mode: Symbol)) | Array(NamedTuple(data: String, mode: Symbol?)) | Array(NamedTuple(data: String)),
                   level : Symbol? = nil, size : Int32? = nil, max_size : Int32? = nil, mode : Symbol? = nil)
      level_sym = (level || :h).as(Symbol)
      max_size = max_size || QRUtil.max_size

      @data = case data
      when String
        QRSegment.new(data: data, mode: mode)
      when Array(NamedTuple(data: String))
        # как в оригинале: элемент массива обязан иметь и :data, и :mode
        raise QRCodeArgumentError.new("Array must contain Hashes with :data and :mode keys")
      when Array(NamedTuple(data: String, mode: Symbol))
        data.map { |seg| QRSegment.new(data: seg[:data], mode: seg[:mode]) }
      when Array(NamedTuple(data: String, mode: Symbol?))
        data.map { |seg| QRSegment.new(data: seg[:data], mode: seg[:mode]) }
      when Array(QRSegment)
        data
      when QRSegment
        data
      else
        raise QRCodeArgumentError.new("data must be a String, QRSegment, or an Array")
      end

      level_value = QRERRORCORRECTLEVEL[level_sym]?

      unless level_value
        raise QRCodeArgumentError.new("Unknown error correction level `#{level_sym.inspect}`")
      end

      @error_correct_level = level_value

      size = size || minimum_version(limit: max_size)

      if size > max_size
        raise QRCodeArgumentError.new("Given size greater than maximum possible size of #{QRUtil.max_size}")
      end

      @version = size
      @module_count = @version * 4 + QRPOSITIONPATTERNLENGTH
      @modules = Array(Array(Bool?)).new(@module_count) { Array(Bool?).new(@module_count, nil) }
      @data_list = multi_segment? ? QRMulti.new(@data.as(Array(QRSegment))) : @data.as(QRSegment).writer
      @data_cache = nil
      make
    end

    # `<tt>checked?</tt>` is called with a +col+ and +row+ parameter. This will
    # return true or false based on whether that coordinate exists in the
    # matrix returned. It would normally be called while iterating through
    # <tt>modules</tt>. A simple example would be:
    #
    #  instance.checked?( 10, 10 ) => true
    #
    def checked?(row, col)
      if !row.between?(0, @module_count - 1) || !col.between?(0, @module_count - 1)
        raise QRCodeRunTimeError.new("Invalid row/column pair: #{row}, #{col}")
      end
      !!@modules[row][col]
    end

    # deprecated-алиас `dark?` из оригинала
    def dark?(row, col)
      checked?(row, col)
    end

    # This is a public method that returns the QR Code you have
    # generated as a string. It will not be able to be read
    # in this format by a QR Code reader, but will give you an
    # idea if the final outout. It takes three optional args
    # +dark+, +light+ and +quiet_zone_size+ which are there for you to choose
    # how the output looks. Here's an example of it's use:
    #
    #  instance.to_s =>
    #  xxxxxxx x  x x   x x  xx  xxxxxxx
    #  x     x  xxx  xxxxxx xxx  x     x
    #  x xxx x  xxxxx x       xx x xxx x
    #
    #  instance.to_s( dark: 'E', light: 'Q' ) =>
    #  EEEEEEEQEQQEQEQQQEQEQQEEQQEEEEEEE
    #  EQQQQQEQQEEEQQEEEEEEQEEEQQEQQQQQE
    #  EQEEEQEQQEEEEEQEQQQQQQQEEQEQEEEQE
    #
    def to_s(dark : String = "x", light : String = " ", quiet_zone_size : Int32 = 0)
      rows = [] of String

      @modules.each do |row|
        cols = light * quiet_zone_size
        row.each do |col|
          cols += (col ? dark : light)
        end
        rows << cols
      end

      quiet_zone_size.times do
        rows.unshift(light * (rows.first.size // light.size))
        rows << light * (rows.first.size // light.size)
      end
      rows.join("\n")
    end

    # Public overide as default inspect is very verbose
    #
    #  RQRCodeCore::QRCode.new("my string to generate", size: 4, level: :h)
    #  => QRCodeCore: @data='...', @error_correct_level=2, @version=4, @module_count=33
    #
    def inspect
      "QRCodeCore: @data='#{@data}', @error_correct_level=#{@error_correct_level}, @version=#{@version}, @module_count=#{@module_count}"
    end

    # Return a symbol for current error connection level
    def error_correction_level
      QRERRORCORRECTLEVEL.key_for(@error_correct_level).not_nil!
    end

    # Return true if this QR Code includes multiple encoded segments
    def multi_segment?
      @data.is_a?(Array)
    end

    # Return a symbol in QRMODE.keys for current mode used
    def mode
      case @data_list
      when QRNumeric
        :mode_number
      when QRAlphanumeric
        :mode_alpha_numk
      else
        :mode_8bit_byte
      end
    end

    protected def make #:nodoc:
      prepare_common_patterns
      make_impl(false, get_best_mask_pattern)
    end

    private def prepare_common_patterns #:nodoc:
      @modules.map! { |_row| Array(Bool?).new(@module_count, nil) }

      place_position_probe_pattern(0, 0)
      place_position_probe_pattern(@module_count - 7, 0)
      place_position_probe_pattern(0, @module_count - 7)
      place_position_adjust_pattern
      place_timing_pattern

      @common_patterns = @modules.map(&.clone)
    end

    private def make_impl(test, mask_pattern) #:nodoc:
      @modules = @common_patterns.map(&.clone)

      place_format_info(test, mask_pattern)
      place_version_info(test) if @version >= 7

      if @data_cache.nil?
        @data_cache = QRCode.create_data(
          @version, @error_correct_level, @data_list
        )
      end

      map_data(@data_cache.not_nil!, mask_pattern)
    end

    private def place_position_probe_pattern(row, col) #:nodoc:
      (-1..7).each do |r|
        next unless (row + r).between?(0, @module_count - 1)

        (-1..7).each do |c|
          next unless (col + c).between?(0, @module_count - 1)

          is_vert_line = (r.between?(0, 6) && (c == 0 || c == 6))
          is_horiz_line = (c.between?(0, 6) && (r == 0 || r == 6))
          is_square = r.between?(2, 4) && c.between?(2, 4)

          is_part_of_probe = is_vert_line || is_horiz_line || is_square
          @modules[row + r][col + c] = is_part_of_probe
        end
      end
    end

    private def get_best_mask_pattern #:nodoc:
      min_lost_point = 0
      pattern = 0

      (0...8).each do |i|
        make_impl(true, i)
        lost_point = QRUtil.get_lost_points(modules)

        if i == 0 || min_lost_point > lost_point
          min_lost_point = lost_point
          pattern = i
        end
      end
      pattern
    end

    private def place_timing_pattern #:nodoc:
      (8...@module_count - 8).each do |i|
        @modules[i][6] = @modules[6][i] = i % 2 == 0
      end
    end

    private def place_position_adjust_pattern #:nodoc:
      positions = QRUtil.get_pattern_positions(@version)

      positions.each do |row|
        positions.each do |col|
          next unless @modules[row][col].nil?

          (-2..2).each do |r|
            (-2..2).each do |c|
              is_part_of_pattern = (r.abs == 2 || c.abs == 2 || (r == 0 && c == 0))
              @modules[row + r][col + c] = is_part_of_pattern
            end
          end
        end
      end
    end

    private def place_version_info(test) #:nodoc:
      bits = QRUtil.get_bch_version(@version)

      (0...18).each do |i|
        mod = (!test && ((bits >> i) & 1) == 1)
        @modules[(i // 3)][i % 3 + @module_count - 8 - 3] = mod
        @modules[i % 3 + @module_count - 8 - 3][(i // 3)] = mod
      end
    end

    private def place_format_info(test, mask_pattern) #:nodoc:
      data = (@error_correct_level << 3 | mask_pattern)
      bits = QRUtil.get_bch_format_info(data)

      QRFORMATINFOLENGTH.times do |i|
        mod = (!test && ((bits >> i) & 1) == 1)

        # vertical
        row = if i < 6
          i
        elsif i < 8
          i + 1
        else
          @module_count - 15 + i
        end
        @modules[row][8] = mod

        # horizontal
        col = if i < 8
          @module_count - i - 1
        elsif i < 9
          15 - i - 1 + 1
        else
          15 - i - 1
        end
        @modules[8][col] = mod
      end

      # fixed module
      @modules[@module_count - 8][8] = !test
    end

    private def map_data(data, mask_pattern) #:nodoc:
      inc = -1
      row = @module_count - 1
      bit_index = 7
      byte_index = 0

      (@module_count - 1).step(to: 1, by: -2) do |col|
        col -= 1 if col <= 6

        loop do
          (0...2).each do |c|
            if @modules[row][col - c].nil?
              dark = false
              if byte_index < data.size && !data[byte_index].nil?
                dark = ((QRUtil.rszf(data[byte_index], bit_index) & 1) == 1)
              end
              mask = QRUtil.get_mask(mask_pattern, row, col - c)
              dark = !dark if mask
              @modules[row][col - c] = dark
              bit_index -= 1

              if bit_index == -1
                byte_index += 1
                bit_index = 7
              end
            end
          end

          row += inc

          if row < 0 || @module_count <= row
            row -= inc
            inc = -inc
            break
          end
        end
      end
    end

    private def minimum_version(limit : Int32 = QRUtil.max_size, version : Int32 = 1) : Int32
      raise QRCodeRunTimeError.new("Data length exceed maximum capacity of version #{limit}") if version > limit

      max_size_bits = QRMAXBITS[error_correction_level][version - 1]

      size_bits = multi_segment? ? @data.as(Array(QRSegment)).sum { |seg| seg.size(version) } : @data.as(QRSegment).size(version)

      return version if size_bits < max_size_bits

      minimum_version(limit: limit, version: version + 1)
    end

    def self.count_max_data_bits(rs_blocks) #:nodoc:
      max_data_bytes = rs_blocks.reduce(0) do |sum, rs_block|
        sum + rs_block.data_count
      end

      max_data_bytes * 8
    end

    def self.create_data(version, error_correct_level, data_list) #:nodoc:
      rs_blocks = QRRSBlock.get_rs_blocks(version, error_correct_level)
      max_data_bits = QRCode.count_max_data_bits(rs_blocks)
      buffer = QRBitBuffer.new(version)

      data_list.write(buffer)
      buffer.end_of_message(max_data_bits)

      if buffer.get_length_in_bits > max_data_bits
        raise QRCodeRunTimeError.new("code length overflow. (#{buffer.get_length_in_bits}>#{max_data_bits}). (Try a larger size!)")
      end

      buffer.pad_until(max_data_bits)

      QRCode.create_bytes(buffer, rs_blocks)
    end

    def self.create_bytes(buffer, rs_blocks) #:nodoc:
      offset = 0
      max_dc_count = 0
      max_ec_count = 0
      dcdata = Array(Array(Int32)).new(rs_blocks.size) { [] of Int32 }
      ecdata = Array(Array(Int32)).new(rs_blocks.size) { [] of Int32 }

      rs_blocks.each_with_index do |rs_block, r|
        dc_count = rs_block.data_count
        ec_count = rs_block.total_count - dc_count
        max_dc_count = {max_dc_count, dc_count}.max
        max_ec_count = {max_ec_count, ec_count}.max

        dcdata_block = Array(Int32).new(dc_count, 0)
        dcdata_block.size.times do |i|
          dcdata_block[i] = 0xff & buffer.buffer[i + offset]
        end
        dcdata[r] = dcdata_block

        offset += dc_count
        rs_poly = QRUtil.get_error_correct_polynomial(ec_count)
        raw_poly = QRPolynomial.new(dcdata[r], rs_poly.get_length - 1)
        mod_poly = raw_poly.mod(rs_poly)

        ecdata_block = Array(Int32).new(rs_poly.get_length - 1, 0)
        ecdata_block.size.times do |i|
          mod_index = i + mod_poly.get_length - ecdata_block.size
          ecdata_block[i] = mod_index >= 0 ? mod_poly.get(mod_index) : 0
        end
        ecdata[r] = ecdata_block
      end

      total_code_count = rs_blocks.reduce(0) do |sum, rs_block|
        sum + rs_block.total_count
      end

      data = Array(Int32).new(total_code_count, 0)
      index = 0

      max_dc_count.times do |i|
        rs_blocks.size.times do |r|
          if i < dcdata[r].size
            data[index] = dcdata[r][i]
            index += 1
          end
        end
      end

      max_ec_count.times do |i|
        rs_blocks.size.times do |r|
          if i < ecdata[r].size
            data[index] = ecdata[r][i]
            index += 1
          end
        end
      end

      data
    end
  end
end
