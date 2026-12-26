# Rendering

Use `PdfExtractor.render_pages/3` to make a thumbnail of the first page.
With PdfExtractor [running](getting-started.md), save the PNG from page
`0` of the [sample invoice](https://raw.githubusercontent.com/nelsonmestevao/pdf_extractor/v0.11.0/priv/fixtures/fatura.pdf)
to the current directory.

```elixir
file = "priv/fixtures/fatura.pdf"
{:ok, %{0 => png}} = PdfExtractor.render_pages(file, 0, width: 200)
File.write!("thumbnail.png", png)
# :ok
```

Each page maps to a PNG binary. You can write it straight to a file
or send it in an HTTP response with the content type `image/png`.

## Choose the image size

Use `:width` for a thumbnail. Give a positive integer in pixels. The image
is exactly that wide, and the height follows the shape of the page.
For example, `width: 333` gives a 333 × 431 PNG on page `0` of the sample
invoice.

Use `:height` in the same way when the height is what must fit. The
image is exactly that high, and the width follows. For example,
`height: 400` gives a 310 × 400 PNG of the same page.

Use `:resolution` to keep the same scale across pages of different sizes.
Give a positive number of pixels per inch. The default is `72`, or one
pixel per PDF point. Passing more than one of the three options raises
`ArgumentError`.

An image of more than 50 million pixels returns an error. PdfExtractor
draws the full page and then cuts out the area, so a small area with a
large `:width` can go over the limit. See [Deployment](deployment.md#limit-memory-use)
to change it.

To check the size, read the width and height from the PNG header and
count the bytes in the binary.

```elixir
{:ok, %{0 => preview}} = PdfExtractor.render_pages(file, 0, resolution: 150)
<<_::binary-size(16), width::32, height::32, _::binary>> = preview
{width, height, byte_size(preview)}
# {1275, 1651, 8926}
```

## Smooth text and lines

Pass `antialias: true` to smooth the edges of letters and lines.
The default is `false`. On this invoice, smoothing makes the thumbnail
larger in bytes while keeping the same pixel size.

```elixir
{:ok, %{0 => smooth}} = PdfExtractor.render_pages(file, 0, width: 200, antialias: true)
{byte_size(png), byte_size(smooth)}
# {1329, 1925}
```

These are the sizes for page `0` of the sample invoice. The byte count
depends on the page content and the PNG encoder.

| Options | Width × height in pixels | Bytes |
| --- | ---: | ---: |
| `width: 200` | 200 × 259 | 1,329 |
| `width: 200, antialias: true` | 200 × 259 | 1,925 |
| `resolution: 72` | 612 × 792 | 3,479 |
| `resolution: 150` | 1,275 × 1,651 | 8,926 |
| `resolution: 300` | 2,550 × 3,301 | 24,496 |

## Check an area by eye

Render the [area](pages-and-areas.md) you plan to read. Keep the box
in PDF points even when you change the image size. Here `:width` sets
the width of the crop.

```elixir
area = %{0 => {0, 180, 595, 260}}
{:ok, %{0 => crop}} = PdfExtractor.render_pages(file, area, width: 600, antialias: true)
File.write!("items.png", crop)
# :ok
```

Open `items.png`. The 600 × 80 image should show the header, both items
and their prices. If an edge cuts through a word, move it out a few
points. Use the same box to [read the table](tables.md) or get the text.

```elixir
{:ok, %{0 => text}} = PdfExtractor.extract_text(file, area)
String.split(text, "\n")
# [
#   "Item Quantidade Avaliar Quantia",
#   "Trabalho 1 1 500,00 € 1 500,00 €",
#   "Mais trabalho 1 25,59 € 25,59 €"
# ]
```

## See what the table finder sees

`PdfExtractor.render_table_finder/3` draws the page with the work of the
table finder on top. Use it when `PdfExtractor.extract_tables/3` misses
a table or splits its cells in the wrong place.

```elixir
area = %{0 => {0, 180, 595, 260}}
opts = [vertical_strategy: :text, horizontal_strategy: :text]
{:ok, %{0 => debug}} = PdfExtractor.render_table_finder(file, area, opts ++ [width: 1190])
File.write!("items-debug.png", debug)
# :ok
```

Open `items-debug.png`. It shows three things.

- A red line for each edge that the finder uses.
- A blue circle where two edges cross.
- A light blue fill for each cell of a table that it found.

In this image, one red line runs down through the first price. That is
why the `:text` strategy [splits that price](tables.md#when-a-table-or-its-rows-are-missing)
into two cells.

The function takes the options of `PdfExtractor.extract_tables/3` and
the image options above. Pass the options of the call you want to
check, and the image shows what that call works from.

A box with one cell is not a table. It gets red lines but no fill.
