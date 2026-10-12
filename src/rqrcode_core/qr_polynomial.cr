# Порт rqrcode_core/qrcode/qr_polynomial.rb

module RQRCodeCore
  class QRPolynomial
    def initialize(num : Array(Int32), shift : Int32)
      raise QRCodeRunTimeError.new("#{num.size}/#{shift}") if num.empty?
      offset = 0

      while offset < num.size && num[offset] == 0
        offset += 1
      end

      @num = Array(Int32).new(num.size - offset + shift, 0)

      (0...num.size - offset).each do |i|
        @num[i] = num[i + offset]
      end
    end

    def get(index)
      @num[index]
    end

    def get_length
      @num.size
    end

    def multiply(e)
      num = Array(Int32).new(get_length + e.get_length - 1, 0)

      (0...get_length).each do |i|
        (0...e.get_length).each do |j|
          num[i + j] = num[i + j] ^ QRMath.gexp(QRMath.glog(get(i)) + QRMath.glog(e.get(j)))
        end
      end

      QRPolynomial.new(num, 0)
    end

    def mod(e)
      if get_length - e.get_length < 0
        return self
      end

      ratio = QRMath.glog(get(0)) - QRMath.glog(e.get(0))
      num = Array(Int32).new(get_length, 0)

      (0...get_length).each do |i|
        num[i] = get(i)
      end

      (0...e.get_length).each do |i|
        num[i] = num[i] ^ QRMath.gexp(QRMath.glog(e.get(i)) + ratio)
      end

      QRPolynomial.new(num, 0).mod(e)
    end
  end
end
