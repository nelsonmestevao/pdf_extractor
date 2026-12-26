# Characters, images and shapes

A PDF page is made of characters, images and drawn shapes. Words, lines
of text and tables are built from them. Most of the time you want the
built result. Read the parts when you need more detail, or when you want
to see why a result looks the way it does.

These examples use the
[sample invoice](https://raw.githubusercontent.com/nelsonmestevao/pdf_extractor/main/priv/fixtures/fatura.pdf)
and a
[sample book](https://raw.githubusercontent.com/nelsonmestevao/pdf_extractor/main/priv/fixtures/frankenstein-mary-shelley.pdf)
with PdfExtractor [running](getting-started.md).

## Read each character

`PdfExtractor.extract_chars/3` returns every character of a page with
its box, font and colors.

```elixir
file = "priv/fixtures/fatura.pdf"
{:ok, %{0 => chars}} = PdfExtractor.extract_chars(file, 0)
length(chars)
# 249

hd(chars)
# %{text: "F", left: 464.25, top: 27.770250000000033, right: 481.0665,
#   bottom: 55.52025000000003, font_name: "NimbusSans-Regular",
#   font_size: 27.75, upright: true,
#   fill_color: [0.22745098, 0.22745098, 0.22745098],
#   stroke_color: [0.22745098, 0.22745098, 0.22745098],
#   mcid: nil, tag: nil}
```

The characters come in the order the PDF draws them. Spaces that the PDF
draws are characters too.

Use the fields to pick characters that words cannot tell apart. This
finds the text set in the largest font.

```elixir
Enum.frequencies_by(chars, & &1.font_size)
# %{9.75 => 207, 11.25 => 24, 12.0 => 12, 27.75 => 6}

chars |> Enum.filter(&(&1.font_size > 20)) |> Enum.map_join(& &1.text)
# "FATURA"
```

A page can hold thousands of characters, and each one is a map. Select
an [area](pages-and-areas.md) when you only need part of a page. For
plain reading, `PdfExtractor.extract_words/3` returns far less data.

A color is a list of numbers from `0.0` to `1.0`: one for gray, three
for red, green and blue, or four for cyan, magenta, yellow and black.
`:upright` is `false` for a character that is rotated.

In a tagged PDF, `:tag` names the marked content that a character is
in, such as `"P"` for a paragraph, and `:mcid` is its number. Both are
`nil` when the PDF has no tags. Images and shapes have the same two
fields. See [Tagged PDFs](tagged-pdfs.md) for how to use them.

## List the images

`PdfExtractor.extract_images/3` lists the images of each page.

```elixir
book = "priv/fixtures/frankenstein-mary-shelley.pdf"
{:ok, %{1 => [image]}} = PdfExtractor.extract_images(book, 1)
image
# %{name: "X5", left: 76.31999682, top: 138.71999422, right: 117.11999512,
#   bottom: 171.11999287000003, pixel_width: 170, pixel_height: 135,
#   bits: 8, color_space: "DeviceRGB", mask: false, mcid: nil, tag: nil}
```

The box says where the image sits on the page, in PDF points.
`:pixel_width` and `:pixel_height` are the size of the picture itself.
Here a picture of 170 by 135 pixels is drawn about 41 points wide.

A page that is one large image and no characters is likely a scan. Its
text needs OCR.

```elixir
{:ok, %{0 => [cover]}} = PdfExtractor.extract_images(book, 0)
{cover.right - cover.left, cover.bottom - cover.top}
# {612.0, 792.0}

PdfExtractor.extract_chars(book, 0)
# {:ok, %{0 => []}}
```

## Save an image as a PNG

The result does not hold the picture. To get it, pass the box of the
image as an area to `PdfExtractor.render_pages/3`. Ask for the width of
the picture to keep every pixel.

```elixir
box = {image.left, image.top, image.right, image.bottom}
{:ok, %{1 => png}} = PdfExtractor.render_pages(book, %{1 => box}, width: image.pixel_width)
File.write!("logo.png", png)
```

This draws that part of the page. Anything the page draws over the
image shows up in the PNG too.

## Read the drawn shapes

`PdfExtractor.extract_shapes/3` returns the lines, rectangles and curves
of a page. A `:line` is one straight line, a `:rect` is a rectangle and
a `:curve` is any other path.

```elixir
{:ok, %{0 => shapes}} = PdfExtractor.extract_shapes(file, 0)
Enum.map(shapes, &{&1.type, &1.left, &1.top, &1.right, &1.bottom})
# [
#   {:rect, 357.75, 190.5, 432.75, 211.5},
#   {:rect, 432.75, 190.5, 507.75, 211.5},
#   {:curve, 29.25, 190.5, 357.75, 211.5},
#   {:curve, 507.75, 190.5, 582.75, 211.5},
#   {:curve, 317.25, 126.75, 586.5, 152.25}
# ]
```

The lines come first, then the rectangles, then the curves. Each shape
also has `:stroke` and `:fill`, which say how it is painted, its
`:line_width`, its colors and its `:points`.

The first four shapes are the dark boxes behind the header of the item
table. The two at the ends are curves because their outer corners are
rounded.

## See why a table is found or missed

`PdfExtractor.extract_tables/3` builds tables from these shapes. On the
invoice it finds only the header row, and the shapes show why: only the
header has boxes. No shape marks the item rows below it.

The edges of the header boxes still give the columns.

```elixir
columns =
  shapes
  |> Enum.filter(&(&1.top == 190.5))
  |> Enum.flat_map(&[&1.left, &1.right])
  |> Enum.uniq()
  |> Enum.sort()
# [29.25, 357.75, 432.75, 507.75, 582.75]
```

Pass them as `:explicit_vertical_lines` to read the rows too. See
[Give the borders yourself](tables.md#give-the-borders-yourself).

## Select an area

All three functions take the same pages and
[areas](pages-and-areas.md) as the rest of the library. An area keeps
the characters, images and shapes that fit fully inside it. Positions
stay relative to the page.

```elixir
{:ok, %{0 => header}} = PdfExtractor.extract_shapes(file, %{0 => {0, 180, 612, 215}})
length(header)
# 4
```
