# PdfExtractor

[![Release](https://img.shields.io/hexpm/v/pdf_extractor.svg)](https://hex.pm/packages/pdf_extractor)
[![Documentation](https://img.shields.io/badge/docs-hexpm-blue.svg)](https://hexdocs.pm/pdf_extractor)
[![Downloads](https://img.shields.io/hexpm/dt/pdf_extractor.svg)](https://hex.pm/packages/pdf_extractor)
[![License](https://img.shields.io/hexpm/l/pdf_extractor.svg)](https://hex.pm/packages/pdf_extractor)
[![Last Commit](https://img.shields.io/github/last-commit/nelsonmestevao/pdf_extractor.svg)](https://github.com/nelsonmestevao/pdf_extractor)

PdfExtractor reads text and tables from PDFs in Elixir. Give it a file path or a PDF
binary and choose whole pages or a specific area.

## What you can extract

- Text from pages or areas
- Words and lines with their positions, and optional font names and sizes
- Blocks of text, such as paragraphs and columns, in reading order
- Matches of a text search with their positions
- Tables with their positions and rows of cells
- Links, notes and other annotations
- Single characters with their fonts and colors
- Images with their positions and pixel sizes
- Drawn lines, rectangles and curves
- The headings, paragraphs and figures of tagged PDFs
- Page sizes, edges and rotations
- Document metadata such as the author and creation date
- PNG images of pages or areas, also with the borders the table finder sees

## Requirements

Use Elixir `~> 1.15` and Erlang/OTP 25 or later.

On first start, Pythonx downloads uv 0.14.0. It uses uv to install Python 3.15,
pdfplumber 0.11.11, and its dependencies. This needs internet access and a writable
cache. Later starts reuse the cached environment.

## Installation

Add `pdf_extractor` to your dependencies in `mix.exs`.

```elixir
def deps do
  [
    {:pdf_extractor, "~> 0.11.0"}
  ]
end
```

Run `mix deps.get`. Add `PdfExtractor` to the children in your application's
supervision tree.

```elixir
children = [PdfExtractor]
Supervisor.start_link(children, strategy: :one_for_one)
```

## Quick start

Save the [sample invoice](https://github.com/nelsonmestevao/pdf_extractor/raw/main/priv/fixtures/fatura.pdf)
as `priv/fixtures/fatura.pdf` in your app and run `iex -S mix`.

Page numbers start at `0`. The `header` box covers the top right corner of the
first page, where the invoice number appears.

```elixir
iex> pdf = "priv/fixtures/fatura.pdf"
...> header = %{0 => {300, 0, 612, 80}}
...> PdfExtractor.extract_text(pdf, header)
{:ok, %{0 => "FATURA\n# 2025010002"}}
iex> {:ok, %{0 => [word | _]}} = PdfExtractor.extract_words(pdf, header, font: true)
...> Map.take(word, [:text, :left, :font_size])
%{text: "FATURA", left: 464.25, font_size: 27.75}
iex> {:ok, %{0 => [table]}} = PdfExtractor.extract_tables(pdf, 0)
...> table.rows
[["Item", "Quantidade", "Avaliar", "Quantia"]]
iex> {:ok, %{0 => page}} = PdfExtractor.extract_page_info(pdf, 0)
...> {page.width, page.height, page.rotation}
{612.0, 792.0, 0}
iex> {:ok, metadata} = PdfExtractor.extract_metadata(pdf)
...> metadata["Producer"]
"Stirling-PDF v0.44.2"
iex> {:ok, %{0 => png}} = PdfExtractor.render_pages(pdf, 0, width: 200)
...> binary_part(png, 0, 8)
<<137, 80, 78, 71, 13, 10, 26, 10>>
```

On this invoice, the default table settings find only the header row.
The last line shows the PNG signature. Use `File.write!/2` to save `png`.

## Guides

- [Getting started](guides/getting-started.md)
- [Pages and areas](guides/pages-and-areas.md)
- [Text and words](guides/text-and-words.md)
- [Tables](guides/tables.md)
- [Links and annotations](guides/links-and-annotations.md)
- [Characters, images and shapes](guides/characters-images-and-shapes.md)
- [Tagged PDFs](guides/tagged-pdfs.md)
- [Rendering](guides/rendering.md)
- [Errors and timeouts](guides/errors-and-timeouts.md)
- [Deployment](guides/deployment.md)

## Example project

Try [TextDrop](https://textdrop.estevao.org) in your browser. Upload a PDF and draw
a box around the text you want to extract.
[View the source on GitHub](https://github.com/francis-build/francis/tree/main/examples/textdrop).

## License and credits

PdfExtractor uses the [MIT license](LICENSE). It calls
[pdfplumber](https://github.com/jsvine/pdfplumber) through
[Pythonx](https://github.com/livebook-dev/pythonx).
