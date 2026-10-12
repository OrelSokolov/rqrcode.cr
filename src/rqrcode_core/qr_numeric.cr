# Порт rqrcode_core/qrcode/qr_numeric.rb

module RQRCodeCore
  NUMERIC = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9']

  class QRNumeric
    NUMBER_LENGTH = {
      3 => 10,
      2 => 7,
      1 => 4,
    } of Int32 => Int32

    def initialize(data : String)
      raise QRCodeArgumentError.new("Not a numeric string `#{data}`") unless QRNumeric.valid_data?(data)

      @data = data
    end

    def self.valid_data?(data)
      data.chars.all? { |c| NUMERIC.includes?(c) }
    end

    def write(buffer)
      buffer.numeric_encoding_start(@data.size)

      @data.size.times do |i|
        if i % 3 == 0
          chars = @data[i, 3]
          bit_length = get_bit_length(chars.size)
          buffer.put(get_code(chars), bit_length)
        end
      end
    end

    private def get_bit_length(length)
      NUMBER_LENGTH[length]
    end

    private def get_code(chars)
      chars.to_i
    end
  end
end
