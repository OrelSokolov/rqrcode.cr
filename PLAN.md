# rqrcode.cr — порт rqrcode

Порт [whitesmith/rqrcode](https://github.com/whitesmith/rqrcode) **2.2.0**
(+ ядро **rqrcode_core 1.2.0**) на Crystal, 1:1 API.
Оригиналы: `~/.rvm/gems/ruby-3.4.5/gems/rqrcode-2.2.0`, `.../rqrcode_core-1.2.0`.

## Статус

**Готово, зелёное**: 83 примера (`crystal spec`):
- `spec/oracle_spec.cr` — 57 кейсов, снятых с настоящих гемов
  (`ruby oracle/cases.rb > oracle/expected.yml`), воспроизводятся 1:1:
  матрицы (v1–v40, все уровни L/M/Q/H, все режимы, мульти-сегменты,
  UTF-8), ошибки (класс+сообщение), HTML/ANSI/SVG (rect+path)/PNG
  (пиксельная геометрия обоих алгоритмов sizing + resize);
- `spec/rqrcode_spec.cr` — 26 юнит-тестов поверх API (QRMath, QRUtil,
  RS-блоки, QRSegment, буфер, рендереры). Test-файлы оригиналов в gem-пакет
  не поставляются, поэтому портированы сценарии из README/API.

## API 1:1

- `RQRCodeCore::QRCode.new(data, level:, size:, max_size:, mode:)`,
  data — String | `QRSegment` | Array сегментов
  (`{data: "foo", mode: :byte_8bit}` | `QRSegment`)
- режимы: `:number` / `:alphanumeric` / `:byte_8bit` (авто-детект),
  уровни: `:l/:m/:q/:h` (дефолт `:h`), версии 1–40, автоподбор версии
- `checked?(row, col)` (+ deprecated `dark?`), `modules`, `module_count`,
  `version`, `mode`, `error_correction_level`, `multi_segment?`, `inspect`, `to_s(dark:, light:, quiet_zone_size:)`
- `RQRCode::QRCode` (обёртка): `as_html`, `as_ansi(light:, dark:, fill_character:, quiet_zone_size:)`,
  `as_svg(fill:, color:, offset:, module_size:, shape_rendering:, standalone:, use_path:, viewbox:, svg_attributes:)`,
  `as_png(size:, border_modules:, module_px_size:, border:, resize_exactly_to:, resize_gte_to:, fill:, color:, file:)`
- Ошибки: `RQRCodeCore::QRCodeArgumentError` (< ArgumentError),
  `RQRCodeCore::QRCodeRunTimeError` — те же сообщения.

## Отличия от Ruby (статическая типизация)

- Опции — именованные аргументы вместо trailing-hash
  (`extract_options!` → `def to_s(dark = "x", ...)`); `as_png` — `**options`
  (семантика «передано/не передано» важна для выбора алгоритма sizing).
- `CORE.new(123)` — ошибка компиляции, а не `QRCodeArgumentError`
  (кейс исключён из oracle).
- `Int#between?` — monkeypatch (Ruby builtin, в Crystal stdlib нет).
- `QRSegment`-ветка `:mode_multi` в `writer` опущена: в оригинале
  недостижима (получила бы String вместо массива и падала в `write`).
- Quirk'и оригинала сохранены намеренно: `as_png(..., border:)` фактически
  игнорируется (используется `border_modules`), целочисленное деление в
  `demerit_points_4`, `get_mask` сравнивает `>` вместо `>=`.

## PNG без chunky_png

Внешних зависимостей нет. `RQRCode::Export::PNG::Image` — мини-замена
ChunkyPNG::Image: RGBA-канва, `new`/`[]=`/`save`/`to_s`/`resize`/
`width`/`height`; resize — точный порт chunky_png `resample_nearest_neighbor`
(Bresenham-шаги с накоплением ошибки, а не floor-масштабирование).
Цвета: `"black"/"white"`, hex 3/6, `[r,g,b]`/`[r,g,b,a]`.
Энкодер: grayscale 8-bit (chunky_png пишет 1-bit — файл крупнее, но
валидный; проверено декодером ChunkyPNG). Опции `color_mode/bit_depth/
interlace/compression` принимаются, но игнорируются.
CRC32 — встроенная таблица (в stdlib не экспортирован).

## Перегенерация oracle

```
ruby oracle/cases.rb > oracle/expected.yml   # против настоящих гемов
crystal spec                                  # 83 примера
```
