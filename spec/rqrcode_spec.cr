# Юнит-тесты порта (test-файлы оригинальных гемов не поставляются в пакете —
# покрытие собрано из README/API rqrcode 2.2.0 + rqrcode_core 1.2.0;
# поведение против оригинала проверяется oracle_spec.cr).

require "spec"
require "../src/rqrcode"

describe RQRCodeCore::QRMath do
  it "glog/gexp — обратные операции" do
    (1...256).each do |n|
      RQRCodeCore::QRMath.gexp(RQRCodeCore::QRMath.glog(n)).should eq n
    end
  end

  it "gexp заворачивает отрицательные и >= 256" do
    RQRCodeCore::QRMath.gexp(-1).should eq RQRCodeCore::QRMath.gexp(254)
    RQRCodeCore::QRMath.gexp(255).should eq RQRCodeCore::QRMath.gexp(0)
  end
end

describe RQRCodeCore::QRUtil do
  it "max_size = число версий" do
    RQRCodeCore::QRUtil.max_size.should eq 40
  end

  it "get_pattern_positions" do
    RQRCodeCore::QRUtil.get_pattern_positions(1).should eq [] of Int32
    RQRCodeCore::QRUtil.get_pattern_positions(7).should eq [6, 22, 38]
    RQRCodeCore::QRUtil.get_pattern_positions(40).should eq [6, 30, 58, 86, 114, 142, 170]
  end

  it "get_bch_format_info детерминирован" do
    RQRCodeCore::QRUtil.get_bch_format_info(0).should eq 0x5412
    RQRCodeCore::QRUtil.get_bch_version(7).should eq 0x07c94
  end

  it "get_length_in_bits по макро-версиям" do
    m = RQRCodeCore::QRMODE[:mode_8bit_byte]
    RQRCodeCore::QRUtil.get_length_in_bits(m, 1).should eq 8
    RQRCodeCore::QRUtil.get_length_in_bits(m, 10).should eq 16
    RQRCodeCore::QRUtil.get_length_in_bits(m, 27).should eq 16
    expect_raises(RQRCodeCore::QRCodeRunTimeError, "Unknown version: 41") do
      RQRCodeCore::QRUtil.get_length_in_bits(m, 41)
    end
  end
end

describe RQRCodeCore::QRRSBlock do
  it "v1/l — один блок 26/19" do
    blocks = RQRCodeCore::QRRSBlock.get_rs_blocks(1, RQRCodeCore::QRERRORCORRECTLEVEL[:l])
    blocks.size.should eq 1
    blocks.first.total_count.should eq 26
    blocks.first.data_count.should eq 19
  end

  it "v5/q — два типа блоков" do
    blocks = RQRCodeCore::QRRSBlock.get_rs_blocks(5, RQRCodeCore::QRERRORCORRECTLEVEL[:q])
    blocks.size.should eq 4
  end
end

describe RQRCodeCore::QRSegment do
  it "авто-режим по данным" do
    RQRCodeCore::QRSegment.new("123").mode.should eq :mode_number
    RQRCodeCore::QRSegment.new("ABC 123").mode.should eq :mode_alpha_numk
    RQRCodeCore::QRSegment.new("abc").mode.should eq :mode_8bit_byte
    RQRCodeCore::QRSegment.new("x", mode: :kanji).mode.should eq :mode_8bit_byte # kanji не поддержан, фолбэк
  end

  it "size = 4 + header + content" do
    seg = RQRCodeCore::QRSegment.new("hello") # byte_8bit
    seg.size(1).should eq 4 + 8 + 5 * 8
    num = RQRCodeCore::QRSegment.new("12345") # number: 1 группа по 3 + пара
    num.size(1).should eq 4 + 10 + (10 + 7)
  end
end

describe RQRCodeCore::QRCode do
  it "версии/размеры матрицы" do
    {1 => 21, 10 => 57, 40 => 177}.each do |version, count|
      qr = RQRCodeCore::QRCode.new("x", size: version, level: :l)
      qr.version.should eq version
      qr.module_count.should eq count
    end
  end

  it "checked?/dark?" do
    qr = RQRCodeCore::QRCode.new("hi", size: 1, level: :m)
    qr.checked?(0, 0).should be_true
    qr.dark?(0, 0).should be_true
    expect_raises(RQRCodeCore::QRCodeRunTimeError, "Invalid row/column pair: 99, 0") do
      qr.checked?(99, 0)
    end
  end

  it "to_s с quiet zone добавляет рамку" do
    qr = RQRCodeCore::QRCode.new("hi", size: 1, level: :m)
    plain = qr.to_s
    zoned = qr.to_s(quiet_zone_size: 2)
    # quiet_zone_size строк сверху и снизу
    zoned.lines.size.should eq plain.lines.size + 4
    # в строке модулей — префикс из quiet_zone_size символов
    zoned.lines.first.size.should eq plain.lines.first.size + 2
  end

  it "автоподбор минимальной версии" do
    RQRCodeCore::QRCode.new("hello world").version.should eq 2
    RQRCodeCore::QRCode.new("hello world", level: :m).version.should eq 1
  end

  it "мульти-сегменты" do
    qr = RQRCodeCore::QRCode.new([{data: "foo", mode: :byte_8bit}, {data: "123", mode: :number}])
    qr.multi_segment?.should be_true
    qr.version.should eq 1
  end

  it "inspect — компактный формат" do
    qr = RQRCodeCore::QRCode.new("my string to generate", size: 4, level: :h)
    qr.inspect.should contain("@error_correct_level=2")
    qr.inspect.should contain("@version=4")
    qr.inspect.should contain("@module_count=33")
  end
end

describe RQRCode::QRCode do
  it "as_html — таблица с module_count строк" do
    qr = RQRCode::QRCode.new("hi", size: 1, level: :m)
    html = qr.as_html
    html.should start_with("<table>")
    html.should end_with("</table>")
    html.scan("<tr>").size.should eq 21
    html.scan("<td").size.should eq 21 * 21
  end

  it "as_ansi — ограждён quiet zone и завершается сбросом" do
    qr = RQRCode::QRCode.new("hi", size: 1, level: :m)
    ansi = qr.as_ansi
    ansi.should start_with("\033[47m")
    ansi.should end_with("\033[m\n")
    # 21 модуль + 2*4 quiet = 29 строк
    ansi.lines.size.should eq 29
  end

  it "as_svg rect — по одному rect на тёмный модуль" do
    qr = RQRCode::QRCode.new("hi", size: 1, level: :m)
    dark = qr.modules.sum { |row| row.count { |c| c == true } }
    qr.as_svg.scan("<rect").size.should eq dark
  end

  it "as_svg path — компактнее rect" do
    qr = RQRCode::QRCode.new("hello world", size: 3)
    qr.as_svg(use_path: true).size.should be < qr.as_svg.size
  end

  it "as_svg dimension = module_count * module_size + 2*offset" do
    qr = RQRCode::QRCode.new("hi", size: 1, level: :m)
    svg = qr.as_svg(module_size: 5, offset: 3)
    svg.should contain(%(width="111" height="111"))
    qr.as_svg(module_size: 5, offset: 3, use_path: true).should contain("translate(3,3) scale(5)")
  end

  it "as_png googleis — размер по умолчанию 120" do
    png = RQRCode::QRCode.new("hello world", size: 4).as_png
    png.width.should eq 120
    png.height.should eq 120
  end

  it "as_png original — размер из module_px_size; border игнорируется (quirk оригинала: используется border_modules)" do
    png = RQRCode::QRCode.new("hello world", size: 4)
      .as_png(module_px_size: 3, border: 5)
    # border = options[:border_modules] (дефолт 4), а не :border — как в rqrcode 2.2.0
    png.width.should eq 33 * 3 + 2 * 4 * 3
  end

  it "as_png file — валидный PNG (проверяется Rust/ChunkyPNG-независимо: сигнатура, IHDR, IEND)" do
    path = File.join(Dir.tempdir, "rqrcode_cr_unit_#{Random::Secure.hex(4)}.png")
    RQRCode::QRCode.new("unit", size: 2, level: :m).as_png(file: path)
    data = File.read(path).to_slice
    data[0, 8].hexstring.should eq "89504e470d0a1a0a"
    data[-8, 8].hexstring.should eq "49454e44ae426082"
    w = IO::ByteFormat::BigEndian.decode(Int32, data[16, 4])
    h = IO::ByteFormat::BigEndian.decode(Int32, data[20, 4])
    w.should eq h
    File.delete(path)
  end

  it "as_png to_s — то же, что file" do
    png = RQRCode::QRCode.new("unit", size: 2, level: :m).as_png
    png.to_s[0, 8].should eq "\x89PNG\x0d\x0a\x1a\x0a"
  end

  it "ошибки API" do
    expect_raises(RQRCodeCore::QRCodeArgumentError, "Unknown error correction level `:z`") do
      RQRCode::QRCode.new("x", level: :z)
    end
    expect_raises(RQRCodeCore::QRCodeRunTimeError, /code length overflow/) do
      RQRCode::QRCode.new("a" * 3000, size: 1, level: :h)
    end
  end
end
