# Text and words

Use `PdfExtractor.extract_text/3` to read a page as a string. This example
reads the first line of the [sample invoice](https://raw.githubusercontent.com/nelsonmestevao/pdf_extractor/v0.11.0/priv/fixtures/fatura.pdf).
Run it from the project root with PdfExtractor [running](getting-started.md).

```elixir
file = "priv/fixtures/fatura.pdf"
{:ok, %{0 => text}} = PdfExtractor.extract_text(file, 0)
text |> String.split("\n") |> List.first()
# "Text Example Bill FATURA"
```

The map uses page numbers as keys, starting at `0`. To read part of a page,
pass a box in PDF points. See [Pages and areas](pages-and-areas.md).

## Keep columns aligned

With the default `layout: false`, the gaps between columns shrink to
single spaces. Try reading the two line items on the invoice.

```elixir
items = %{0 => {0, 220, 595, 250}}
{:ok, %{0 => plain}} = PdfExtractor.extract_text(file, items)
IO.puts(plain)
```

```text
Trabalho 1 1 500,00 € 1 500,00 €
Mais trabalho 1 25,59 € 25,59 €
```

Pass `layout: true` to add spaces and blank lines that reflect where the
text sits on the page. View the result in a fixed-width font.

```elixir
{:ok, %{0 => aligned}} = PdfExtractor.extract_text(file, items, layout: true)
IO.puts(aligned)
```

```text
      Trabalho                                     1          1 500,00 € 1 500,00 €
      Mais trabalho                                1            25,59 €   25,59 €
```

The quantities now line up. If you need a list of cells, see [Tables](tables.md).

## Read the value beside a label

Use `PdfExtractor.extract_words/3` when a field can move from one invoice
to the next. Find the word that labels the total.

```elixir
{:ok, %{0 => words}} = PdfExtractor.extract_words(file, 0)
label = Enum.find(words, &(&1.text == "Total:"))
# %{text: "Total:", left: 438.0, right: 462.441, top: 346.89225, bottom: 356.64225}
```

Each word has a bounding box. Measure `:left` and `:right` in points from
the left edge of the page, and `:top` and `:bottom` down from the top.

The amount spans three words. Keep words to the right of the label whose
boxes overlap it vertically. Sort them from left to right and join them.

```elixir
words
|> Enum.filter(fn word ->
  word.left >= label.right and word.top < label.bottom and word.bottom > label.top
end)
|> Enum.sort_by(& &1.left)
|> Enum.map_join(" ", & &1.text)
# "1 525,59 €"
```

This assumes the label exists and the amount ends the line. If
`Enum.find/2` returns `nil`, skip the lookup. If another field follows the
amount, use its left edge as a cutoff.

## Find headings by font

Pass `font: true` to add `:font_name` and `:font_size` to each word.
The size is in points. The largest word on this page is the invoice heading.

```elixir
{:ok, %{0 => styled}} = PdfExtractor.extract_words(file, 0, font: true)
heading = Enum.max_by(styled, & &1.font_size)
{heading.text, heading.font_name, heading.font_size}
# {"FATURA", "NimbusSans-Regular", 27.75}
```

A change in font or size can split a word. The order can change too.
On this page, the first word changes from `"Text"` to `"FATURA"`. Use the
boxes if you need to compare results across the two calls.

## Read text stored as ActualText

Some PDFs draw a symbol and store the text it stands for in a field called
`ActualText`. In this [sample PDF](https://raw.githubusercontent.com/nelsonmestevao/pdf_extractor/v0.11.0/priv/fixtures/actual-text.pdf),
the digits in `42` and the `a` in `Paid` exist only in that field.
Both functions read them without an extra option.

```elixir
sample = "priv/fixtures/actual-text.pdf"
PdfExtractor.extract_text(sample, 0)
# {:ok, %{0 => "Total: 42\nPaid"}}

{:ok, %{0 => parts}} = PdfExtractor.extract_words(sample, 0)
Enum.map(parts, & &1.text)
# ["Total:", "42", "Paid"]
```

Keep words even if their box has zero width. In this file, `"42"` has
the same value for `:left` and `:right`.
