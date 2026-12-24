# Tables

Use `PdfExtractor.extract_tables/3` to get the rows and bounding box of
each table. With PdfExtractor [running](getting-started.md), read both
pages of the [sample invoice](https://raw.githubusercontent.com/nelsonmestevao/pdf_extractor/v0.11.0/priv/fixtures/fatura.pdf).

```elixir
file = "priv/fixtures/fatura.pdf"
PdfExtractor.extract_tables(file)
# {:ok,
#  %{
#    0 => [
#      %{
#        rows: [["Item", "Quantidade", "Avaliar", "Quantia"]],
#        left: 29.25,
#        right: 582.75,
#        top: 190.5,
#        bottom: 211.5
#      }
#    ],
#    1 => []
#  }}
```

Each page maps to a list of tables. Each row lists cells from left to right.
On page `0`, the default settings pick up only the header. Page `1` has no
detected tables, so its list is empty.

## Use the table box as an area

Pass the edges in the order `{left, top, right, bottom}` to read the text
inside the box. The values are [PDF points](pages-and-areas.md), measured
from the top left of the page.

```elixir
{:ok, %{0 => [table]}} = PdfExtractor.extract_tables(file, 0)
box = {table.left, table.top, table.right, table.bottom}
PdfExtractor.extract_text(file, %{0 => box})
# {:ok, %{0 => "Item Quantidade Avaliar Quantia"}}
```

You can also pass this box to `PdfExtractor.render_pages/3` to see what the
table covers. Here the two items sit in the next 50 points below the header.
Keep the same width and start at the bottom edge.

```elixir
below = {table.left, table.bottom, table.right, table.bottom + 50}
PdfExtractor.extract_text(file, %{0 => below})
# {:ok, %{0 => "Trabalho 1 1 500,00 € 1 500,00 €\nMais trabalho 1 25,59 € 25,59 €"}}
```

## Choose how to find borders

Set `:vertical_strategy` for columns and `:horizontal_strategy` for rows.
You can use a different strategy for each.

| Strategy | What counts as a border | When to try it |
| --- | --- | --- |
| `:lines` (default) | Drawn lines and the sides of rectangles | Cells have visible borders. |
| `:lines_strict` | Lines only | Shaded boxes or other rectangles create extra cells. |
| `:text` | Edges inferred from words that line up | Gaps between words mark the columns or rows. |

On this invoice, ignoring rectangles loses even the header.

```elixir
PdfExtractor.extract_tables(file, 0,
  vertical_strategy: :lines_strict,
  horizontal_strategy: :lines_strict
)
# {:ok, %{0 => []}}
```

## Tell missing cells from empty ones

Try finding columns from words and rows from lines. The first row shows
both kinds of gaps.

```elixir
{:ok, %{0 => [mixed]}} =
  PdfExtractor.extract_tables(file, 0,
    vertical_strategy: :text,
    horizontal_strategy: :lines
  )

hd(mixed.rows)
# [nil, nil, "devedor:", "", "1 52", "5,59 €"]
```

`nil` means the grid has no separate cell at that spot. An empty string
means it found a cell but read no text in it. Keep both in place so the
remaining values stay in their columns.

## When a table or its rows are missing

[Render the area](rendering.md) to check that it includes the header and
the outer borders. Leave out nearby text that could look like part of the
table. If the rows have no borders, try `:text` in both directions.

```elixir
area = %{0 => {0, 180, 595, 260}}
{:ok, %{0 => [items]}} =
  PdfExtractor.extract_tables(file, area,
    vertical_strategy: :text,
    horizontal_strategy: :text
  )

items.rows
# [
#   ["Item", "Quantidade", "Avaliar", "Quantia"],
#   ["", "", "", ""],
#   ["Trabalho", "1 1 5", "00,00 € 1 5", "00,00 €"],
#   ["", "", "", ""],
#   ["Mais trabalho", "1", "25,59 €", "25,59 €"]
# ]
```

Check the values before you use them. Here the inferred borders split
the first price and the row total. For invoices with this layout, read
the last column on its own to keep both amounts intact.

```elixir
PdfExtractor.extract_text(file, %{0 => {510, 220, 580, 250}})
# {:ok, %{0 => "1 500,00 €\n25,59 €"}}
```

If the columns move, use [word positions](text-and-words.md) to find
the column heading first.
