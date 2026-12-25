# Links and annotations

Use `PdfExtractor.extract_hyperlinks/3` to get the addresses that a PDF
links to. This example reads both pages of a
[sample PDF with links](https://raw.githubusercontent.com/nelsonmestevao/pdf_extractor/main/priv/fixtures/annotations.pdf)
with PdfExtractor [running](getting-started.md).

```elixir
file = "priv/fixtures/annotations.pdf"
{:ok, pages} = PdfExtractor.extract_hyperlinks(file)
Map.new(pages, fn {page, links} -> {page, Enum.map(links, & &1.uri)} end)
# %{
#   0 => ["https://hexdocs.pm/pdf_extractor", "mailto:hello@example.com"],
#   1 => ["https://github.com/nelsonmestevao/pdf_extractor"]
# }
```

Each page maps to a list of links. A page without links gives `[]`.

## Read the text of a link

A link does not hold its text. It holds an address and a box, which is
the part of the page that a reader clicks.

```elixir
{:ok, %{0 => [link | _]}} = PdfExtractor.extract_hyperlinks(file, 0)
link
# %{subtype: "Link", uri: "https://hexdocs.pm/pdf_extractor", title: nil,
#   contents: nil, left: 70.0, top: 80.0, right: 152.0, bottom: 96.0}
```

Pass the box as an [area](pages-and-areas.md) to read the text under it.

```elixir
box = {link.left, link.top, link.right, link.bottom}
PdfExtractor.extract_text(file, %{0 => box})
# {:ok, %{0 => "Read the docs"}}
```

Text extraction keeps only the characters that fit fully inside the box.
If a link box is tight and a letter goes missing, widen the box by a
point or two.

## Find addresses written in the text

An address that is only printed on the page is not a link. Use
`PdfExtractor.search/4` with a regular expression to find those.

```elixir
PdfExtractor.search(file, ~S"https?://\S+", 0, regex: true)
# {:ok, %{0 => []}}
```

This page prints no addresses, so the list is empty.

## Read notes, highlights and other annotations

Links are one kind of annotation. Use `PdfExtractor.extract_annotations/3`
to get them all. The `:subtype` says what each one is, with the name
that the PDF uses.

```elixir
{:ok, %{0 => annotations}} = PdfExtractor.extract_annotations(file, 0)
Enum.map(annotations, &{&1.subtype, &1.uri})
# [
#   {"Link", "https://hexdocs.pm/pdf_extractor"},
#   {"Link", "mailto:hello@example.com"},
#   {"Link", nil},
#   {"Text", nil},
#   {"Highlight", nil}
# ]
```

| Subtype | What it is |
| --- | --- |
| `"Link"` | A link. It has a `:uri` when it opens an address, and `nil` when it goes to another page of the document. |
| `"Text"` | A note. |
| `"Highlight"`, `"Underline"`, `"StrikeOut"` | A mark over text. |
| `"FreeText"` | Text typed on the page. |
| `"Widget"` | A form field. |

The third link above has no address because it goes to the next page.
`PdfExtractor.extract_hyperlinks/3` leaves it out.

A note keeps its words in `:contents`. Most PDF writers put the name of
the author in `:title`.

```elixir
for %{subtype: "Text"} = note <- annotations, do: {note.title, note.contents}
# [{"José", "Check the total: 25,59 €"}]
```

A highlight has a box but not the text it covers. Read the text the
same way as for a link.

```elixir
highlight = Enum.find(annotations, &(&1.subtype == "Highlight"))
box = {highlight.left, highlight.top, highlight.right, highlight.bottom}
PdfExtractor.extract_text(file, %{0 => box})
# {:ok, %{0 => "Read the docs"}}
```

## Select by area

Both functions take the same pages and areas as the others. With an
area, you get the annotations that are fully inside it.

```elixir
PdfExtractor.extract_hyperlinks(file, %{0 => {0, 100, 612, 130}})
# {:ok,
#  %{
#    0 => [
#      %{subtype: "Link", uri: "mailto:hello@example.com", title: nil,
#        contents: nil, left: 70.0, top: 110.0, right: 132.0, bottom: 126.0}
#    ]
#  }}
```
