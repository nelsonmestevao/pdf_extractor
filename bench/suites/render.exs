defmodule PdfExtractor.Bench.Suites.Render do
  @moduledoc false
  @behaviour PdfExtractor.Bench.Suite

  @impl true
  def title, do: "Rendering"

  @impl true
  def description do
    """
    Renders one page to a PNG image with `render_pages/3`. This shows what an image costs and how the
    cost grows with its size.

    There are two inputs: the first page of the invoice, which is mostly blank, and a page of the
    book, which is full of text. Every call opens the file, draws one page and packs it as a PNG.

    How to read the names:

    - `width` is the width of the image in pixels. `resolution` is in pixels per inch. They are two
      ways to set the same thing: on these pages, resolution 72 gives an image 612 pixels wide.
    - `antialias` smooths the edges of text and lines. Compare it with the job of the same size
      without it.
    - `page` renders the full page. `area` renders a box of 200 by 100 points, about 4% of the page.

    At the same resolution, the area took about half as long as the full page. Compare
    `area, resolution 150` with `page, resolution 150`.

    At the same output width, the area took about 2.4 times as long as the full page. Compare
    `area, width 800` with `page, width 800`. The library scales the full page until the area is
    800 pixels wide, then crops it. For this box, it draws a page 2,448 pixels wide.

    The size of each image, to relate time to output:

    | Job | Pixels | Invoice PNG (bytes) | Book PNG (bytes) |
    | --- | --- | ---: | ---: |
    | page, width 200 | 200 x 259 | 1,329 | 2,947 |
    | page, width 400 | 400 x 518 | 2,234 | 8,425 |
    | page, resolution 72 | 612 x 792 | 3,479 | 14,038 |
    | page, width 800 | 800 x 1036 | 4,782 | 20,271 |
    | page, width 800, antialias | 800 x 1036 | 9,674 | 44,826 |
    | page, resolution 150 | 1275 x 1651 | 8,926 | 39,386 |
    | page, width 1600 | 1600 x 2071 | 12,627 | 54,229 |
    | page, resolution 300 | 2550 x 3301 | 24,496 | 108,846 |
    | page, resolution 300, antialias | 2550 x 3301 | 40,018 | 220,042 |
    | area, resolution 150 | 416 x 208 | 1,592 | 4,472 |
    | area, width 800 | 800 x 400 | 2,514 | 9,753 |
    """
  end

  # Both areas are 200 by 100 points, about 4% of a 612 by 792 point page.
  @impl true
  def inputs do
    [
      {"invoice page (one table, 40 KB file)", %{path: "priv/fixtures/fatura.pdf", page: 0, area: {29, 180, 229, 280}}},
      {"book page (full of text, 4 MB file)",
       %{path: "priv/fixtures/frankenstein-mary-shelley.pdf", page: 13, area: {76, 315, 276, 415}}}
    ]
  end

  @impl true
  def jobs do
    %{
      "page, width 200" => &render_page(&1, width: 200),
      "page, width 400" => &render_page(&1, width: 400),
      "page, width 800" => &render_page(&1, width: 800),
      "page, width 800, antialias" => &render_page(&1, width: 800, antialias: true),
      "page, width 1600" => &render_page(&1, width: 1600),
      "page, resolution 72" => &render_page(&1, resolution: 72),
      "page, resolution 150" => &render_page(&1, resolution: 150),
      "page, resolution 300" => &render_page(&1, resolution: 300),
      "page, resolution 300, antialias" => &render_page(&1, resolution: 300, antialias: true),
      "area, resolution 150" => &render_area(&1, resolution: 150),
      "area, width 800" => &render_area(&1, width: 800)
    }
  end

  defp render_page(%{path: path, page: page}, opts), do: render(path, page, opts)

  defp render_area(%{path: path, page: page, area: area}, opts), do: render(path, %{page => area}, opts)

  defp render(path, pages, opts) do
    {:ok, _images} = PdfExtractor.render_pages(path, pages, [timeout: :infinity] ++ opts)
  end
end
