# Oracle spec: порт обязан воспроизвести oracle/expected.yml (снятом с
# настоящего rqrcode 2.2.0 + rqrcode_core 1.2.0 через oracle/cases.rb) —
# 1:1 те же case id. Значения — escape-протокол \n/\t/\r, как в остальных шардах.

require "spec"
require "../src/rqrcode"

EXPECTED = begin
  hash = {} of String => String
  File.read("#{__DIR__}/../oracle/expected.yml").each_line do |line|
    if line.includes?('\t')
      id, value = line.split('\t', 2)
      hash[id] = value.chomp
    end
  end
  hash
end

def unescape(value)
  value.gsub("\\n", "\n").gsub("\\t", "\t").gsub("\\r", "\r").gsub("\\\\", "\\")
end

def check(id, value)
  (EXPECTED[id]? || "MISSING #{id}").should eq escape(value.to_s)
end

def escape(value)
  value.gsub("\\", "\\\\").gsub("\n", "\\n").gsub("\t", "\\t").gsub("\r", "\\r")
end

def err(&block)
  yield
  "NO_ERROR"
rescue e : RQRCodeCore::QRCodeArgumentError | RQRCodeCore::QRCodeRunTimeError
  "#{e.class}: #{e.message}"
end

CORE = RQRCodeCore::QRCode
FULL = RQRCode::QRCode

def png_rows(png : RQRCode::Export::PNG::Image)
  (0...png.height).map { |y|
    (0...png.width).map { |x| RQRCode::Export::PNG::Color.grayscale(png[x, y]) < 128 ? 1 : 0 }.join
  }.join("|")
end

describe "RQRCodeCore oracle" do
  # --- Ядро: to_s (матрица) --------------------------------------------------

  it "core_to_s_1" do
    check "core_to_s_1", CORE.new("hello world", size: 1, level: :m).to_s
  end

  it "core_to_s_h" do
    check "core_to_s_h", CORE.new("hello world").to_s
  end

  it "core_to_s_custom_chars" do
    check "core_to_s_custom_chars", CORE.new("hello world", size: 1, level: :m).to_s(dark: "E", light: "Q")
  end

  it "core_to_s_quiet_zone" do
    check "core_to_s_quiet_zone", CORE.new("hi", size: 2, level: :l).to_s(quiet_zone_size: 2)
  end

  it "core_to_s_numeric" do
    check "core_to_s_numeric", CORE.new("12345678901234567", size: 3, level: :m, mode: :number).to_s
  end

  it "core_to_s_alphanumeric" do
    check "core_to_s_alphanumeric", CORE.new("HELLO WORLD 123", size: 2, level: :m, mode: :alphanumeric).to_s
  end

  it "core_to_s_utf8" do
    check "core_to_s_utf8", CORE.new("привет мир", size: 4, level: :q).to_s
  end

  {:l, :m, :q, :h}.each do |lvl|
    it "core_to_s_lvl_#{lvl}" do
      check "core_to_s_lvl_#{lvl}", CORE.new("hello", size: 3, level: lvl).to_s
    end
  end

  it "core_to_s_v1" do
    check "core_to_s_v1", CORE.new("1", size: 1, level: :q).to_s
  end

  it "core_to_s_v7" do
    check "core_to_s_v7", CORE.new("a" * 60, size: 7, level: :m).to_s
  end

  it "core_to_s_v10" do
    check "core_to_s_v10", CORE.new("b" * 100, size: 10, level: :h).to_s
  end

  it "core_to_s_v40" do
    check "core_to_s_v40", CORE.new("z" * 2900, size: 40, level: :l).to_s
  end

  it "core_autoversion" do
    check "core_autoversion", CORE.new("hello world").version
  end

  it "core_autoversion_long" do
    check "core_autoversion_long", CORE.new("Lorem ipsum dolor sit amet, consectetur adipiscing elit. " * 4).version
  end

  # --- Ядро: атрибуты ---------------------------------------------------------

  it "core_attrs" do
    qr = CORE.new("hello world", size: 5, level: :m)
    check "core_attrs", "#{qr.version}|#{qr.module_count}|#{qr.error_correction_level}|#{qr.mode}|#{qr.multi_segment?}|#{qr.modules.size}|#{qr.modules.first.size}|#{qr.checked?(0, 0)}|#{qr.checked?(10, 10)}"
  end

  it "core_mode_numeric_auto" do
    check "core_mode_numeric_auto", CORE.new("12345").mode
  end

  it "core_mode_alpha_auto" do
    check "core_mode_alpha_auto", CORE.new("HELLO").mode
  end

  it "core_mode_byte_auto" do
    check "core_mode_byte_auto", CORE.new("hel_lo").mode
  end

  it "core_inspect" do
    # в оригинале inspect содержит адрес объекта — сравниваем детерминированный хвост
    actual = CORE.new("my string to generate", size: 4, level: :h).inspect
    check "core_inspect", actual.sub(/^.*?@error_correct_level/, "@error_correct_level")
  end

  # --- Ядро: мульти-сегменты --------------------------------------------------

  it "core_multi_to_s" do
    check "core_multi_to_s", CORE.new([{data: "foo", mode: :byte_8bit}, {data: "BAR1", mode: :alphanumeric}, {data: "123", mode: :number}]).to_s
  end

  it "core_multi_attrs" do
    q = CORE.new([{data: "foo", mode: :byte_8bit}, {data: "123", mode: :number}])
    check "core_multi_attrs", "#{q.version}|#{q.multi_segment?}|#{q.mode}"
  end

  it "core_segment_to_s" do
    check "core_segment_to_s", CORE.new(RQRCodeCore::QRSegment.new("seg hello")).to_s
  end

  # --- Ядро: ошибки -----------------------------------------------------------

  it "err_bad_level" do
    check "err_bad_level", err { CORE.new("x", level: :z) }
  end

  it "err_size_too_big" do
    check "err_size_too_big", err { CORE.new("x", size: 41) }
  end

  it "err_data_overflow" do
    check "err_data_overflow", err { CORE.new("a" * 3000, size: 1, level: :h) }
  end

  it "err_exceed_max" do
    check "err_exceed_max", err { CORE.new("a" * 4000, level: :l, max_size: 5) }
  end

  it "err_bad_mode" do
    check "err_bad_mode", err { CORE.new("hello", mode: :number) }
  end

  it "err_alpha_lowercase" do
    check "err_alpha_lowercase", err { CORE.new("hello", mode: :alphanumeric) }
  end

  it "err_checked_oob" do
    check "err_checked_oob", err { CORE.new("hi", size: 1).checked?(99, 0) }
  end

  it "err_array_bad_hash" do
    check "err_array_bad_hash", err { CORE.new([{data: "foo"}] of NamedTuple(data: String)) }
  end

  it "err_segment_bad_mode" do
    check "err_segment_bad_mode", err { CORE.new(RQRCodeCore::QRSegment.new("x", mode: :kanji)) }
  end
end

describe "RQRCode oracle" do
  # --- RQRCode::QRCode (полный гем) -------------------------------------------

  it "full_to_s" do
    check "full_to_s", FULL.new("hello world", size: 3).to_s
  end

  it "full_modules" do
    check "full_modules", FULL.new("hello world", size: 3).modules.map { |r| r.map { |c| c ? 1 : 0 }.join }.join(",")
  end

  # --- as_html ----------------------------------------------------------------

  it "html_default" do
    check "html_default", FULL.new("hi", size: 1, level: :m).as_html
  end

  it "html_2" do
    check "html_2", FULL.new("hello world", size: 2, level: :l).as_html.size
  end

  # --- as_ansi ----------------------------------------------------------------

  it "ansi_default" do
    check "ansi_default", FULL.new("hi", size: 1, level: :m).as_ansi
  end

  it "ansi_custom" do
    check "ansi_custom", FULL.new("hi", size: 1, level: :m).as_ansi(light: "[L]", dark: "[D]", fill_character: "..", quiet_zone_size: 1)
  end

  # --- as_svg -----------------------------------------------------------------

  it "svg_default" do
    check "svg_default", FULL.new("hi", size: 1, level: :m).as_svg
  end

  it "svg_fill_color_shape" do
    check "svg_fill_color_shape", FULL.new("hi", size: 1, level: :m).as_svg(fill: "fff", color: "0f0f0f", shape_rendering: "optimizeSpeed")
  end

  it "svg_offset_module_size" do
    check "svg_offset_module_size", FULL.new("hi", size: 1, level: :m).as_svg(offset: 3, module_size: 5)
  end

  it "svg_not_standalone" do
    check "svg_not_standalone", FULL.new("hi", size: 1, level: :m).as_svg(standalone: false)
  end

  it "svg_viewbox" do
    check "svg_viewbox", FULL.new("hi", size: 1, level: :m).as_svg(viewbox: true)
  end

  it "svg_path" do
    check "svg_path", FULL.new("hi", size: 1, level: :m).as_svg(use_path: true)
  end

  it "svg_path_fill" do
    check "svg_path_fill", FULL.new("hello", size: 3, level: :m).as_svg(use_path: true, fill: "ffffff", color: "000")
  end

  it "svg_path_v7" do
    check "svg_path_v7", FULL.new("a" * 60, size: 7, level: :m).as_svg(use_path: true)
  end

  it "svg_attributes" do
    check "svg_attributes", FULL.new("hi", size: 1, level: :m).as_svg(svg_attributes: {"id" => "qr", "data-x" => "1"})
  end

  it "svg_named_color" do
    check "svg_named_color", FULL.new("hi", size: 1, level: :m).as_svg(color: :red, fill: :white, use_path: true)
  end

  # --- as_png -------------------------------------------------------------------

  it "png_googleis_default" do
    qr4 = FULL.new("hello world", size: 4)
    png = qr4.as_png
    check "png_googleis_default", png_rows(png)
  end

  it "png_googleis_size31" do
    qr4 = FULL.new("hello world", size: 4)
    png = qr4.as_png(size: 31, border_modules: 2)
    check "png_googleis_size31", png_rows(png)
  end

  it "png_original" do
    qr4 = FULL.new("hello world", size: 4)
    png = qr4.as_png(module_px_size: 3, border: 5, fill: "white", color: "black")
    check "png_original", png_rows(png)
  end

  it "png_resize_exact" do
    qr4 = FULL.new("hello world", size: 4)
    png = qr4.as_png(module_px_size: 2, border: 3, resize_exactly_to: 64)
    check "png_resize_exact", png_rows(png)
  end

  it "png_resize_gte" do
    qr4 = FULL.new("hello world", size: 4)
    png = qr4.as_png(resize_gte_to: 121)
    check "png_resize_gte", png_rows(png)
  end

  it "png_rgb_colors" do
    qr4 = FULL.new("hello world", size: 4)
    png = qr4.as_png(fill: [255, 128, 0], color: [0, 0, 255])
    check "png_rgb_colors", png_rows(png)
  end

  it "png_save_and_bytes" do
    qr4 = FULL.new("hello world", size: 4)
    path = File.join(Dir.tempdir, "rqrcode_cr_oracle_#{Random::Secure.hex(4)}.png")
    qr4.as_png(file: path)
    data = File.read(path).to_slice
    ihdr_w = IO::ByteFormat::BigEndian.decode(Int32, data[16, 4])
    ihdr_h = IO::ByteFormat::BigEndian.decode(Int32, data[20, 4])
    check "png_save_and_bytes", "#{data[0, 8].hexstring}|#{ihdr_w}x#{ihdr_h}|#{data[-8, 8].hexstring}"
    File.delete(path)
  end
end
