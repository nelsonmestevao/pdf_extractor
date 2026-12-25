# Pages and areas

To read the invoice number on the first page, pass a map with the page
number as the key and a box around the digits as the value.

```elixir
file = "priv/fixtures/fatura.pdf"
number = {504, 58, 572, 71}
PdfExtractor.extract_text(file, %{0 => number})
# {:ok, %{0 => "2025010002"}}
```

These examples use the [sample invoice](https://raw.githubusercontent.com/nelsonmestevao/pdf_extractor/v0.11.0/priv/fixtures/fatura.pdf)
with PdfExtractor [running](getting-started.md).

## Select pages

Page numbers start at `0`. Use the second argument to choose what to read.

| Second argument | What you get |
| --- | --- |
| `0` | First page |
| `[0, 1]` | First and second pages |
| `[]` or no argument | All pages |
| `%{0 => number, 1 => nil}` | One box on the first page and the whole second page |
| `%{0 => [box1, box2]}` | Two boxes on the first page, in the order you gave them |

An empty map `%{}` selects **no pages** and returns `{:ok, %{}}`.
Pass `[]` to read every page.

PdfExtractor skips negative numbers and pages past the end. The other
pages keep their numbers. This invoice has two pages.

```elixir
{:ok, pages} = PdfExtractor.extract_text(file, [-1, 1, 2])
Map.keys(pages)
# [1]

PdfExtractor.extract_text(file, 2)
# {:ok, %{}}
```

## Check the page size

Use `PdfExtractor.extract_page_info/3` to get the width, height,
rotation and edges of each page. It takes page numbers only. Omit them
to count all the pages with `map_size/1`.

```elixir
{:ok, pages} = PdfExtractor.extract_page_info(file)
map_size(pages)
# 2

pages[0]
# %{width: 612.0, height: 792.0, rotation: 0,
#   left: 0.0, top: 0.0, right: 612.0, bottom: 792.0}
```

A box is `{x0, y0, x1, y1}` in PDF points. There are 72 points per inch.
The first pair marks the top left corner of the box. The second pair
marks the bottom right corner.

Measure both corners from the **top left of the page**. Move right to
increase x and down to increase y. The invoice number box starts 504
points from the left and 58 points from the top.

On most pages the top left corner is `{0, 0}`. Some pages start at other
coordinates, even negative ones. The `left`, `top`, `right` and `bottom`
edges show where the page sits. The box of a whole page is
`{left, top, right, bottom}`.

A box can cross the page edge. Text, words and tables include everything
inside the box, even what is drawn off the page. Images are cut to the
page. A box fully outside the page returns `{:error, %Pythonx.Error{}}`.

## Find a field on a sample page

Use `PdfExtractor.render_pages/3` to make a preview. Open the PNG at
its full size and read the pixel positions of the field's corners.

```elixir
{:ok, %{0 => png}} = PdfExtractor.render_pages(file, 0)
File.write!("invoice.png", png)
# :ok
```

At the default 72 pixels per inch, one pixel spans one point. If you
render at `resolution: 144`, divide the pixel coordinates by two.

For a closer fit, look up a known value with `PdfExtractor.extract_words/3`.
Round the edges out to keep the whole word inside the box.

```elixir
{:ok, %{0 => words}} = PdfExtractor.extract_words(file, 0)
word = Enum.find(words, &(&1.text == "2025010002"))
number = {floor(word.left), floor(word.top), ceil(word.right), ceil(word.bottom)}
# {504, 58, 572, 71}
```

Text extraction keeps only characters that fit fully inside the box.
Moving the left edge into the first digit drops that digit.

```elixir
PdfExtractor.extract_text(file, %{0 => {511, 58, 572, 71}})
# {:ok, %{0 => "025010002"}}
```

Leave room for longer numbers if you reuse the box on other invoices.
If the field moves, [find it by its label](text-and-words.md#read-the-value-beside-a-label).

## Read several areas in one call

A single tuple gives you one string. A list gives you one string per
box, even when the list holds only one box.

```elixir
PdfExtractor.extract_text(file, %{0 => [number]})
# {:ok, %{0 => ["2025010002"]}}

total = {515, 340, 575, 360}
areas = %{0 => [number, total]}
PdfExtractor.extract_text(file, areas)
# {:ok, %{0 => ["2025010002", "1 525,59 €"]}}
```

## Use the same boxes for words, tables and images

The page map keeps the same keys. A list of boxes adds one level
to each page's result.

| Function | One box | List of boxes |
| --- | --- | --- |
| `PdfExtractor.extract_words/3` | List of word maps | List of word lists |
| `PdfExtractor.extract_tables/3` | List of table maps | List of table lists |
| `PdfExtractor.render_pages/3` | PNG binary | List of PNG binaries |

The invoice number is one word. The total spans three.

```elixir
{:ok, %{0 => groups}} = PdfExtractor.extract_words(file, areas)
Enum.map(groups, fn words -> Enum.map(words, & &1.text) end)
# [["2025010002"], ["1", "525,59", "€"]]
```

An area with no tables keeps its place. The number box has none.
The second box surrounds the table header.

```elixir
header = {0, 180, 595, 260}
{:ok, %{0 => groups}} = PdfExtractor.extract_tables(file, %{0 => [number, header]})
Enum.map(groups, &length/1)
# [0, 1]
```

To check both crops, save the two PNGs in the same order.

```elixir
{:ok, %{0 => [number_png, total_png]}} =
  PdfExtractor.render_pages(file, areas, resolution: 144, antialias: true)

File.write!("number.png", number_png)
# :ok
File.write!("total.png", total_png)
# :ok
```

See [Tables](tables.md) for how PdfExtractor finds cell borders and
[Rendering](rendering.md) for how to size the images.
