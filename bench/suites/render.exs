defmodule PdfExtractor.Bench.Suites.Render do
  @moduledoc false
  @behaviour PdfExtractor.Bench.Suite

  @impl true
  def title, do: "Rendering"

  @impl true
  def description do
    """
    Renders one page to a PNG image with `render_pages/3`. Compare the medians for the
    same page at different widths to see how the pixel count affects the time.

    There are two inputs: the first page of the invoice, which is mostly blank, and a page of the
    book, which is full of text. Every call opens the file, draws one page and packs it as a PNG.

    How to read the names:

    - `width` is the width of the image in pixels. `resolution` is in pixels per inch. They are two
      ways to set the same thing: on these pages, resolution 72 gives an image 612 pixels wide.
    - `antialias` smooths the edges of text and lines. Compare it with the job of the same size
      without it.
    - `page` renders the full page, which measures 612 by 792 points. `area` renders a box
      of 200 by 100 points on that page.

    Compare `area, resolution 150` with `page, resolution 150` to keep the scale the same.
    Then compare `area, width 800` with `page, width 800` to keep the output width the same.
    For each pair, divide the area median by the full-page median to see how long the area
    takes relative to the page.

    The library draws the full page before it crops the image. When you set `width` for an
    area, the library scales the full page to give the area that width. For this box at
    800 pixels wide, it draws a page 2,448 pixels wide.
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
