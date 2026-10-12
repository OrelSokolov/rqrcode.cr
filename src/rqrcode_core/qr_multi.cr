# Порт rqrcode_core/qrcode/qr_multi.rb

module RQRCodeCore
  class QRMulti
    def initialize(data : Array(QRSegment))
      @data = data
    end

    def write(buffer)
      @data.each { |seg| seg.writer.write(buffer) }
    end
  end
end
