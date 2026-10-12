# Порт rqrcode_core/qrcode/qr_math.rb

module RQRCodeCore
  class QRMath
    EXP_TABLE = begin
      exp_table = Array(Int32).new(256, 0)

      (0...8).each do |i|
        exp_table[i] = 1 << i
      end

      (8...256).each do |i|
        exp_table[i] = exp_table[i - 4] \
          ^ exp_table[i - 5] \
          ^ exp_table[i - 6] \
          ^ exp_table[i - 8]
      end

      exp_table
    end

    LOG_TABLE = begin
      log_table = Array(Int32).new(256, 0)
      (0...255).each do |i|
        log_table[EXP_TABLE[i]] = i
      end
      log_table
    end

    def self.glog(n)
      raise QRCodeRunTimeError.new("glog(#{n})") if n < 1
      LOG_TABLE[n]
    end

    def self.gexp(n)
      while n < 0
        n += 255
      end

      while n >= 256
        n -= 255
      end

      EXP_TABLE[n]
    end
  end
end
