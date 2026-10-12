#!/usr/bin/env ruby
# Oracle cases for rqrcode.cr — порт rqrcode 2.2.0 + rqrcode_core 1.2.0.
#
# Запуск против ОРИГИНАЛЬНЫХ гемов (см. AGENTS.md, oracle-first):
#   ruby oracle/cases.rb > oracle/expected.yml
#
# Каждая строка: "<case_id>\t<value>". Те же case id зеркалятся 1:1 в
# spec/oracle_spec.cr; порт обязан воспроизвести expected.yml точно.
# Многострочные значения (to_s, SVG, ANSI) — escape-протокол \n/\t/\r.

gem "rqrcode", "= 2.2.0"
gem "rqrcode_core", "= 1.2.0"
require "rqrcode"
require "rqrcode_core"

def case_run(id, value)
  value = value.to_s.gsub("\\", "\\\\\\\\").gsub("\n", "\\n").gsub("\t", "\\t").gsub("\r", "\\r")
  puts "#{id}\t#{value}"
end

def err(&block)
  yield
  "NO_ERROR"
rescue => e
  "#{e.class}: #{e.message}"
end

CORE = RQRCodeCore::QRCode
FULL = RQRCode::QRCode

# --- Ядро: to_s (матрица) --------------------------------------------------

case_run "core_to_s_1", CORE.new("hello world", size: 1, level: :m).to_s
case_run "core_to_s_h", CORE.new("hello world").to_s
case_run "core_to_s_custom_chars", CORE.new("hello world", size: 1, level: :m).to_s(dark: "E", light: "Q")
case_run "core_to_s_quiet_zone", CORE.new("hi", size: 2, level: :l).to_s(quiet_zone_size: 2)

# разные режимы
case_run "core_to_s_numeric", CORE.new("12345678901234567", size: 3, level: :m, mode: :number).to_s
case_run "core_to_s_alphanumeric", CORE.new("HELLO WORLD 123", size: 2, level: :m, mode: :alphanumeric).to_s
case_run "core_to_s_utf8", CORE.new("привет мир", size: 4, level: :q).to_s

# уровни коррекции на одной версии
%w[l m q h].each do |lvl|
  case_run "core_to_s_lvl_#{lvl}", CORE.new("hello", size: 3, level: lvl.to_sym).to_s
end

# версии: маленькая, средняя, >=7 (version info), большая
case_run "core_to_s_v1", CORE.new("1", size: 1, level: :q).to_s
case_run "core_to_s_v7", CORE.new("a" * 60, size: 7, level: :m).to_s
case_run "core_to_s_v10", CORE.new("b" * 100, size: 10, level: :h).to_s
case_run "core_to_s_v40", CORE.new("z" * 2900, size: 40, level: :l).to_s

# автоподбор версии
case_run "core_autoversion", CORE.new("hello world").version
case_run "core_autoversion_long", CORE.new("Lorem ipsum dolor sit amet, consectetur adipiscing elit. " * 4).version

# --- Ядро: атрибуты ---------------------------------------------------------

qr = CORE.new("hello world", size: 5, level: :m)
case_run "core_attrs", "#{qr.version}|#{qr.module_count}|#{qr.error_correction_level}|#{qr.mode}|#{qr.multi_segment?}|#{qr.modules.size}|#{qr.modules.first.size}|#{qr.checked?(0, 0)}|#{qr.checked?(10, 10)}"
case_run "core_mode_numeric_auto", CORE.new("12345").mode
case_run "core_mode_alpha_auto", CORE.new("HELLO").mode
case_run "core_mode_byte_auto", CORE.new("hel_lo").mode
case_run "core_inspect", CORE.new("my string to generate", size: 4, level: :h).inspect.sub(/^.*?@error_correct_level/, "@error_correct_level")

# --- Ядро: мульти-сегменты --------------------------------------------------

case_run "core_multi_to_s", CORE.new([{ data: "foo", mode: :byte_8bit }, { data: "BAR1", mode: :alphanumeric }, { data: "123", mode: :number }]).to_s
case_run "core_multi_attrs", begin
  q = CORE.new([{ data: "foo", mode: :byte_8bit }, { data: "123", mode: :number }])
  "#{q.version}|#{q.multi_segment?}|#{q.mode}"
end

# QRSegment напрямую
case_run "core_segment_to_s", CORE.new(RQRCodeCore::QRSegment.new(data: "seg hello", mode: nil)).to_s

# --- Ядро: ошибки -----------------------------------------------------------

case_run "err_bad_level", err { CORE.new("x", level: :z) }
case_run "err_size_too_big", err { CORE.new("x", size: 41) }
case_run "err_data_overflow", err { CORE.new("a" * 3000, size: 1, level: :h) }
case_run "err_exceed_max", err { CORE.new("a" * 4000, level: :l, max_size: 5) }
case_run "err_bad_mode", err { CORE.new("hello", mode: :number) }
case_run "err_alpha_lowercase", err { CORE.new("hello", mode: :alphanumeric) }
case_run "err_checked_oob", err { CORE.new("hi", size: 1).checked?(99, 0) }
# err_bad_data_type (CORE.new(123)) неприменим: в Crystal это ошибка компиляции
case_run "err_array_bad_hash", err { CORE.new([{ data: "foo" }]) }
case_run "err_segment_bad_mode", err { CORE.new(RQRCodeCore::QRSegment.new(data: "x", mode: :kanji)) }

# --- RQRCode::QRCode (полный гем) -------------------------------------------

fq = FULL.new("hello world", size: 3)
case_run "full_to_s", fq.to_s
case_run "full_modules", fq.modules.map { |r| r.map { |c| c ? 1 : 0 }.join }.join(",")

# --- as_html ----------------------------------------------------------------

case_run "html_default", FULL.new("hi", size: 1, level: :m).as_html
case_run "html_2", FULL.new("hello world", size: 2, level: :l).as_html.length

# --- as_ansi ----------------------------------------------------------------

case_run "ansi_default", FULL.new("hi", size: 1, level: :m).as_ansi
case_run "ansi_custom", FULL.new("hi", size: 1, level: :m).as_ansi(light: "[L]", dark: "[D]", fill_character: "..", quiet_zone_size: 1)

# --- as_svg -----------------------------------------------------------------

case_run "svg_default", FULL.new("hi", size: 1, level: :m).as_svg
case_run "svg_fill_color_shape", FULL.new("hi", size: 1, level: :m).as_svg(fill: "fff", color: "0f0f0f", shape_rendering: "optimizeSpeed")
case_run "svg_offset_module_size", FULL.new("hi", size: 1, level: :m).as_svg(offset: 3, module_size: 5)
case_run "svg_not_standalone", FULL.new("hi", size: 1, level: :m).as_svg(standalone: false)
case_run "svg_viewbox", FULL.new("hi", size: 1, level: :m).as_svg(viewbox: true)
case_run "svg_path", FULL.new("hi", size: 1, level: :m).as_svg(use_path: true)
case_run "svg_path_fill", FULL.new("hello", size: 3, level: :m).as_svg(use_path: true, fill: "ffffff", color: "000")
case_run "svg_path_v7", FULL.new("a" * 60, size: 7, level: :m).as_svg(use_path: true)
case_run "svg_attributes", FULL.new("hi", size: 1, level: :m).as_svg(svg_attributes: { "id" => "qr", "data-x" => "1" })
case_run "svg_named_color", FULL.new("hi", size: 1, level: :m).as_svg(color: :red, fill: :white, use_path: true)

# --- as_png (геометрия пикселей, снятая с ChunkyPNG-объекта) ----------------

def png_rows(png, size)
  # luminance (ITU-R 601) — так же считает порт; to_grayscale_bytes chunky_png
  # возвращает синий канал, для порога ч/б это менее показательно
  (0...size).map { |y| (0...size).map { |x|
    c = png[x, y]
    gray = (ChunkyPNG::Color.r(c) * 0.299 + ChunkyPNG::Color.g(c) * 0.587 + ChunkyPNG::Color.b(c) * 0.114).round
    gray < 128 ? 1 : 0
  }.join }.join("|")
end

qr4 = FULL.new("hello world", size: 4)
png = qr4.as_png
case_run "png_googleis_default", png_rows(png, png.width)

png = qr4.as_png(size: 31, border_modules: 2)
case_run "png_googleis_size31", png_rows(png, png.width)

png = qr4.as_png(module_px_size: 3, border: 5, fill: "white", color: "black")
case_run "png_original", png_rows(png, png.width)

png = qr4.as_png(module_px_size: 2, border: 3, resize_exactly_to: 64)
case_run "png_resize_exact", png_rows(png, png.width)

png = qr4.as_png(resize_gte_to: 121)
case_run "png_resize_gte", png_rows(png, png.width)

png = qr4.as_png(fill: [255, 128, 0], color: [0, 0, 255])
case_run "png_rgb_colors", png_rows(png, png.width)

case_run "png_save_and_bytes", begin
  require "tempfile"
  f = Tempfile.new("qr")
  qr4.as_png(file: f.path)
  data = File.binread(f.path)
  f.close; f.unlink
  ihdr = data.unpack("x16NN") # width, height после sig+len+тип IHDR
  "#{data[0, 8].unpack("H*")[0]}|#{ihdr.join("x")}|#{data[-8, 8].unpack("H*")[0]}"
end
