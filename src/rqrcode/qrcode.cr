# Порт rqrcode/qrcode/qrcode.rb

module RQRCode # :nodoc:
  class QRCode
    getter qrcode : RQRCodeCore::QRCode

    def initialize(data : String | RQRCodeCore::QRSegment | Array(RQRCodeCore::QRSegment) | Array(NamedTuple(data: String, mode: Symbol)) | Array(NamedTuple(data: String, mode: Symbol?)) | Array(NamedTuple(data: String)),
                   level : Symbol? = nil, size : Int32? = nil, max_size : Int32? = nil, mode : Symbol? = nil)
      @qrcode = RQRCodeCore::QRCode.new(data, level, size, max_size, mode)
    end

    def to_s(dark : String = "x", light : String = " ", quiet_zone_size : Int32 = 0)
      @qrcode.to_s(dark, light, quiet_zone_size)
    end

    # deprecated в оригинале
    def modules
      @qrcode.modules
    end
  end
end
