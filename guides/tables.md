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
| `:explicit` | Only the lines you give | You know where the columns or rows are. |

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
the first price and the row total. To see where the borders fall, draw
them with [`PdfExtractor.render_table_finder/3`](rendering.md#see-what-the-table-finder-sees). For invoices with this layout, read
the last column on its own to keep both amounts intact.

```elixir
PdfExtractor.extract_text(file, %{0 => {510, 220, 580, 250}})
# {:ok, %{0 => "1 500,00 €\n25,59 €"}}
```

If the columns move, use [word positions](text-and-words.md) to find
the column heading first.

## Give the borders yourself

When you know where the columns are, pass the lines yourself. Use
`:explicit_vertical_lines` for x positions and `:explicit_horizontal_lines`
for y positions, in PDF points from the top left of the page.

The header cells already mark the columns of this invoice. Pass
`cells: true` to get the box of each cell, then take the left edge of each
one and the right edge of the table.

```elixir
{:ok, %{0 => [header]}} = PdfExtractor.extract_tables(file, 0, cells: true)
[cells] = header.cells
columns = Enum.map(cells, fn {left, _top, _right, _bottom} -> left end) ++ [header.right]
# [29.25, 357.75, 432.75, 507.75, 582.75]
```

The two items end near 235 and 252 points from the top. Use the
`:explicit` strategy in both directions to build the grid from your lines
alone.

```elixir
{:ok, %{0 => [items]}} =
  PdfExtractor.extract_tables(file, 0,
    vertical_strategy: :explicit,
    horizontal_strategy: :explicit,
    explicit_vertical_lines: columns,
    explicit_horizontal_lines: [header.top, header.bottom, 235, 252]
  )

items.rows
# [
#   ["Item", "Quantidade", "Avaliar", "Quantia"],
#   ["Trabalho", "1", "1 500,00 €", "1 500,00 €"],
#   ["Mais trabalho", "1", "25,59 €", "25,59 €"]
# ]
```

Both prices are whole now. The `:explicit` strategy needs two or more
lines. With the other strategies, your lines add to the ones they find.

## Read or render one cell

With `cells: true`, each table has `:cells` next to `:rows`, in the same
order. Each cell is a box, `{left, top, right, bottom}`, or `nil` where
the row has no cell. A box works as an [area](pages-and-areas.md).

```elixir
{:ok, %{0 => [items]}} =
  PdfExtractor.extract_tables(file, 0,
    vertical_strategy: :explicit,
    horizontal_strategy: :explicit,
    explicit_vertical_lines: columns,
    explicit_horizontal_lines: [header.top, header.bottom, 235, 252],
    cells: true
  )

total = items.cells |> List.last() |> List.last()
# {507.75, 235.0, 582.75, 252.0}

PdfExtractor.extract_text(file, %{0 => total})
# {:ok, %{0 => "25,59 €"}}
```

## Tune how lines become cells

PdfExtractor first collects lines, then looks for the points where they
cross, and builds cells from those points. These options change each
step. They take PDF points, except the two word counts.

| Option | Default | What it does |
| --- | ---: | --- |
| `:snap_tolerance` | `3` | Moves lines this close to each other onto one line. |
| `:join_tolerance` | `3` | Joins two pieces of the same line when their ends are this close. |
| `:edge_min_length` | `3` | Drops lines shorter than this after the snap and the join. |
| `:edge_min_length_prefilter` | `1` | Drops drawn lines shorter than this before the snap and the join. |
| `:intersection_tolerance` | `3` | Counts two lines as crossing when they come this close. |
| `:min_words_vertical` | `3` | With `:text`, the number of words that must line up to make a vertical line. |
| `:min_words_horizontal` | `1` | With `:text`, the number of words that must line up to make a horizontal line. |
| `:text_x_tolerance` | `3` | The widest gap between two characters of one word. |
| `:text_y_tolerance` | `3` | How far apart the tops of two characters of one line can be. |

The snap, join and intersection options also come with an `_x_` and a
`_y_` form, such as `:snap_x_tolerance`, to set one direction only.

Every [word option](text-and-words.md#change-how-words-are-split) works
for tables under a `text_` prefix. For example,
`text_keep_blank_chars: true` keeps drawn spaces inside the words that
the `:text` strategy lines up. Pass `text_layout: true` to keep the
spaces and line breaks that show where the text sits in each cell.

Change one option at a time and compare the rows. On this invoice, the
header is made of four shapes that touch. With no room for error, only
the two middle shapes still form cells.

```elixir
{:ok, %{0 => [strict]}} = PdfExtractor.extract_tables(file, 0, intersection_tolerance: 0)
strict.rows
# [["Quantidade", "Avaliar"]]
```
