# Tagged PDFs

A tagged PDF says what each part of a page is: a heading, a paragraph,
a figure, a list item. The tags form a tree, the structure tree. Screen
readers use it to read the page aloud in the right order.

Not every PDF has tags. Word processors and many report tools write
them. Scans and older files often do not. Without tags, every page
gives an empty list.

These examples use a
[sample tagged PDF](https://raw.githubusercontent.com/nelsonmestevao/pdf_extractor/main/priv/fixtures/tagged.pdf)
with PdfExtractor [running](getting-started.md).

## Read the tree

`PdfExtractor.extract_structure_tree/3` returns the top elements of each
page. Each element has a `:type`, which is its tag, and `:children`.

```elixir
file = "priv/fixtures/tagged.pdf"
{:ok, %{0 => [document]}} = PdfExtractor.extract_structure_tree(file, 0)
document.type
# "Document"

Enum.map(document.children, &{&1.type, &1.mcids})
# [{"H1", [0]}, {"P", [1]}, {"Figure", [2]}, {"Sect", []}]
```

The page holds a heading, a paragraph, a figure and a section. The
section has no content of its own. Its content is in its children.

Pass a page number or a list of page numbers. The function does not
take areas.

## Find the text of an element

An element does not hold its text. It holds `:mcids`, the numbers of the
pieces of the page that belong to it. Each character has the number of
its piece as `:mcid`.

```elixir
{:ok, %{0 => chars}} = PdfExtractor.extract_chars(file, 0)

text = fn element ->
  chars |> Enum.filter(&(&1.mcid in element.mcids)) |> Enum.map_join(& &1.text)
end

heading = Enum.find(document.children, &(&1.type == "H1"))
text.(heading)
# "Annual report"
```

The numbers start again on each page, so match the characters of a page
with the elements of the same page.

Walk the tree to get an outline of the page.

```elixir
defmodule Outline do
  def of(element, text, depth \\ 0) do
    [{depth, element.type, text.(element)} | Enum.flat_map(element.children, &of(&1, text, depth + 1))]
  end
end

Outline.of(document, text)
# [
#   {0, "Document", ""},
#   {1, "H1", "Annual report"},
#   {1, "P", "Sales grew in every region."},
#   {1, "Figure", ""},
#   {1, "Sect", ""},
#   {2, "P", "Costs stayed flat."}
# ]
```

## Read what a figure shows

A figure has no text, but its author can describe it. `:alt_text` holds
that description.

```elixir
figure = Enum.find(document.children, &(&1.type == "Figure"))
figure.alt_text
# "A blue box that stands for a chart"
```

Images and shapes have an `:mcid` too. Use it to find what the figure
draws and where.

```elixir
{:ok, %{0 => shapes}} = PdfExtractor.extract_shapes(file, 0)
[box] = Enum.filter(shapes, &(&1.mcid in figure.mcids))
{box.type, box.left, box.top, box.right, box.bottom}
# {:rect, 72.0, 132.0, 172.0, 192.0}
```

Pass that box to `PdfExtractor.render_pages/3` to get a
[picture of the figure](rendering.md).

## Other fields

| Field | What it holds |
| --- | --- |
| `:actual_text` | The text that the element stands for, when it differs from what is drawn. |
| `:lang` | The language of the element, such as `"en-GB"`. |
| `:title` | A title for the element. |
| `:id` | A name that other parts of the PDF use to point to the element. |

A field that the PDF does not set is `nil`.

## Skip page numbers and other artifacts

Authors mark content that is not part of the document, such as page
numbers and running headers, as an artifact. It is not in the tree.
Its characters have the `:tag` `"Artifact"` and no `:mcid`.

```elixir
PdfExtractor.extract_text(file, 0)
# {:ok, %{0 => "Annual report\nSales grew in every region.\nCosts stayed flat.\nPage 1"}}

chars |> Enum.filter(&(&1.tag == "Artifact")) |> Enum.map_join(& &1.text)
# "Page 1"
```

To read a page without them, keep the characters that have an `:mcid`.
