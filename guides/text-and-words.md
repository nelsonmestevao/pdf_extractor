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

## Search for text

Use `PdfExtractor.search/4` when you know what the text says and want to
know where it is. The pattern is plain text by default.

```elixir
{:ok, %{0 => [match]}} = PdfExtractor.search(file, "Elixir Company", 0)
match
# %{text: "Elixir Company", left: 48.0, top: 139.89225,
#   right: 118.866375, bottom: 149.64225, groups: []}
```

Each match has the edges of the box around it, like a word. The search
reads the same lines as `PdfExtractor.extract_text/3`, with one space
between words, so a match can cover several words but not two lines.

Pass `regex: true` to use a regular expression. The text of each group
comes back in `:groups`.

```elixir
{:ok, %{0 => [date]}} =
  PdfExtractor.search(file, ~S"Data: (\w+) (\d+), (\d+)", 0, regex: true)

date.groups
# ["Jun", "21", "2025"]
```

To get only the value after a label, wrap the value in a group and pass
its number as `:main_group`. The match then has the text and the box of
that group alone.

```elixir
{:ok, %{0 => [total]}} =
  PdfExtractor.search(file, "(?m)^Total: (.+)$", 0, regex: true, main_group: 1)

{total.text, total.left}
# {"1 525,59 €", 522.0}
```

Python runs the pattern, so the syntax is the one of its
[`re`](https://docs.python.org/3/library/re.html) module. `^` and `$`
match the start and the end of the whole text. The `(?m)` at the start
makes them match at each line. Pass `case_sensitive: false` to ignore
the case of letters.

Use the box as an [area](pages-and-areas.md) to check a match by eye.

```elixir
box = {total.left, total.top, total.right, total.bottom}
{:ok, %{0 => png}} = PdfExtractor.render_pages(file, %{0 => box}, resolution: 144)
File.write!("total.png", png)
# :ok
```

## Read a page line by line

Use `PdfExtractor.extract_text_lines/3` to get each line of text with
its box. The lines are the same as in `PdfExtractor.extract_text/3`.

```elixir
{:ok, %{0 => lines}} = PdfExtractor.extract_text_lines(file, 0)
Enum.find(lines, &String.starts_with?(&1.text, "Total:"))
# %{text: "Total: 1 525,59 €", left: 438.0, top: 346.89225,
#   right: 567.98746875, bottom: 356.64225}
```

The boxes let you split a page into columns. On this invoice, the lines
that end before the middle of the page form the address block.

```elixir
lines |> Enum.filter(&(&1.right < 300)) |> Enum.map(& &1.text)
# ["Projeto de lei para:", "Elixir Company"]
```

Pass `layout: true` to keep the gaps between columns inside each line.
The spaces at both ends are removed unless you also pass `strip: false`.

## Read paragraphs and columns

`PdfExtractor.extract_text/3` reads straight across the page, so two
columns end up mixed line by line. `PdfExtractor.extract_text_boxes/3`
first groups the lines that sit close together into boxes, then puts the
boxes in reading order.

```elixir
{:ok, %{0 => boxes}} = PdfExtractor.extract_text_boxes(file, 0, line_margin: 2)
Enum.map(boxes, & &1.text)
# ["Text Example Bill", "Projeto de lei para:\nElixir Company",
#  "Item\nTrabalho\nMais trabalho",
#  "FATURA\n# 2025010002\nJun 21, 2025\n1 525,59 €", "Data:\nSaldo devedor:",
#  "Quantidade\n1\n1", "Avaliar\n1 500,00 €\n25,59 €",
#  "Quantia\n1 500,00 €\n25,59 €", "Subtotal:\nImposto (0%):\nTotal:",
#  "1 525,59 €\n0,00 €\n1 525,59 €"]
```

Each column of the item table is one box here. Each box also has
`:left`, `:top`, `:right` and `:bottom`.

`:line_margin` sets how far apart two lines of one box can be, as a
share of the height of a line. It defaults to `0.5`, which keeps
paragraphs apart. The `2` above joins lines with a full blank line
between them.

On a page of prose, the default gives one box for each paragraph.

```elixir
book = "priv/fixtures/frankenstein-mary-shelley.pdf"
{:ok, %{5 => paragraphs}} = PdfExtractor.extract_text_boxes(book, 5)
Enum.map(paragraphs, &String.slice(&1.text, 0, 40))
# ["Everything must have a beginning, to spe",
#  "beginning must be linked to something th",
#  "Many and long were the conversations bet",
#  "to which I was a devout but nearly silen",
#  "Night waned upon this talk, and even the"]
```

The first line of each paragraph here is indented, so it lands in a box
of its own.

| Option | Default | What it does |
| --- | ---: | --- |
| `:line_margin` | `0.5` | How far apart two lines of one box can be. |
| `:char_margin` | `2.0` | How far apart two characters of one line can be. Lower it to keep close columns apart. |
| `:word_margin` | `0.1` | The gap from which a space goes between two characters. |
| `:line_overlap` | `0.5` | How much two characters must overlap in height to share a line. |
| `:boxes_flow` | `0.5` | How the boxes are ordered, from `-1.0` (by horizontal position) to `1.0` (by vertical position). `false` orders them by where they start. |
| `:detect_vertical` | `false` | Also finds text that runs down the page. |
| `:all_texts` | `false` | Also reads the text inside figures. |

## Fix doubled and look-alike characters

Some PDFs draw each letter twice, a little apart, to make text look
bold. The text then reads like `"TToottaall"`. Pass `dedupe_chars: true`
to drop a character that is drawn again on top of itself.

```elixir
PdfExtractor.extract_text(file, 0, dedupe_chars: true)
```

Two such characters can be up to 1 point apart. Change that with
`:dedupe_tolerance`.

Some characters look like others but are not equal to them, such as the
ligature `ﬁ` and the letters `fi`, or a full-width `Ａ` and `A`. A search
for one does not find the other. Pass `unicode_norm: :nfkc` to turn
them into the plain ones.

```elixir
PdfExtractor.extract_words(file, 0, unicode_norm: :nfkc)
```

`:unicode_norm` takes `:nfc`, `:nfd`, `:nfkc` or `:nfkd`. Use `:nfc` to
join a letter and its accent into one character, and `:nfd` to split
them.

Both options work for text, words, searches, lines, characters and
tables.

## Change how words are split

PdfExtractor builds words from single characters. Two characters join
when the gap between them is small enough, and a space ends a word.
The word options change these rules. Take the total of the invoice,
which has spaces inside the amount.

```elixir
total = %{0 => {430, 340, 580, 360}}
texts = fn opts ->
  {:ok, %{0 => words}} = PdfExtractor.extract_words(file, total, opts)
  Enum.map(words, & &1.text)
end

texts.([])
# ["Total:", "1", "525,59", "€"]
```

Pass `keep_blank_chars: true` to keep the spaces that the PDF draws
inside a word. The amount is now one word with one box.

```elixir
texts.(keep_blank_chars: true)
# ["Total:", "1 525,59 €"]
```

Pass `split_at_punctuation: true` to make a word of each punctuation
mark, or a string to choose the marks.

```elixir
texts.(split_at_punctuation: ":")
# ["Total", ":", "1", "525,59", "€"]
```

| Option | Default | What it does |
| --- | ---: | --- |
| `:x_tolerance` | `3` | The widest gap, in points, between two characters of one word. |
| `:y_tolerance` | `3` | How far apart, in points, the tops of two characters of one line can be. |
| `:x_tolerance_ratio`, `:y_tolerance_ratio` | none | The same limits as a share of the font size. |
| `:keep_blank_chars` | `false` | Keeps drawn spaces inside words. |
| `:split_at_punctuation` | `false` | Makes a word of each punctuation mark. |
| `:expand_ligatures` | `true` | Turns a ligature such as `ﬁ` into its letters. |
| `:use_text_flow` | `false` | Reads characters in the order the PDF draws them. |
| `:line_dir`, `:char_dir` | `:ttb`, `:ltr` | The direction of lines, and of characters in a line. |
| `:line_dir_rotated`, `:char_dir_rotated` | `:ltr`, `:ttb` | The same for text that is not upright. |

The same options work with `PdfExtractor.extract_text/3`,
`PdfExtractor.search/4` and `PdfExtractor.extract_text_lines/3`. For
[tables](tables.md), add a `text_` prefix, as in `:text_keep_blank_chars`.

If letters of one word come apart, raise `:x_tolerance`. If two words
run together, lower it. A ratio such as `x_tolerance_ratio: 0.15` works
better than points on pages that mix small and large text.

## Read text that runs another way

A direction is `:ttb` (top to bottom), `:btt`, `:ltr` (left to right) or
`:rtl`. For a page written from right to left, pass `char_dir: :rtl`.

Text that runs up the side of a page is not upright. By default its
characters are read from top to bottom, which spells such a label
backwards. Pass `char_dir_rotated: :btt` to read it from the bottom up.

To see which words are rotated, pass `direction: true`. Each word gets
`:upright` and `:direction`.

```elixir
{:ok, %{0 => [word | _]}} = PdfExtractor.extract_words(file, 0, direction: true)
{word.text, word.upright, word.direction}
# {"Text", true, :ltr}
```

## Tune the layout

With `layout: true`, `:x_density` sets how many points make one
character and `:y_density` how many make one line. The defaults are
`7.25` and `13`. Lower `:x_density` to keep narrow columns apart.

```elixir
PdfExtractor.extract_text(file, total, layout: true)
# {:ok, %{0 => "                     \n Total:      1 525,59 €"}}

PdfExtractor.extract_text(file, total, layout: true, x_density: 4)
# {:ok, %{0 => "                                      \n  Total:               1 525,59  €    "}}
```

`:layout_width_chars` and `:layout_height_chars` set the size of the
text in characters and lines. `:x_shift` and `:y_shift` move the corner
the layout measures from.

## Find text by color

Pass `color: true` to add `:fill_color` and `:stroke_color` to each
word. A color is a list of numbers from `0.0` to `1.0`: one for gray,
three for red, green and blue, or four for cyan, magenta, yellow and
black. On this invoice, the table header is printed in white.

```elixir
{:ok, %{0 => colored}} = PdfExtractor.extract_words(file, 0, color: true)
for %{fill_color: [1.0, 1.0, 1.0]} = word <- colored, do: word.text
# ["Item", "Quantidade", "Avaliar", "Quantia"]
```

A change of color splits a word, as a change of font does.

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
