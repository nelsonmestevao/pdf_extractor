defmodule PdfExtractor.Bench.Suites.Text do
  @moduledoc false
  @behaviour PdfExtractor.Bench.Suite

  @impl true
  def title, do: "Text extraction options"

  @impl true
  def description do
    """
    Shows what the options of `extract_text/3` cost. Every scenario reads the same single page, so
    the gap to "default" is the cost, or the gain, of the option.

    - **default**: the page number and no options.
    - **layout: true**: keeps the position of the text by padding it with spaces and blank lines.
    - **one area**: only the top band of the page, the first of the four areas below.
    - **four areas**: the page cut into four bands, from top to bottom. No band cuts through a line,
      so together they return the same text as "default".
    - **whole page as an area**: one area as large as the page. It returns the same text as
      "default", so the gap is the cost of using an area at all.

    There are two inputs. The sparse page is page 0 of `fatura.pdf`, an invoice with 12 short lines
    (275 characters). The dense page is page 5 of `frankenstein-mary-shelley.pdf`, a full page of
    prose with 37 lines (2,623 characters). Page numbers start at 0.

    Compare scenarios within one input. Every call also opens the file and reads the whole page, even
    when it asks for a small area, so do not expect a quarter of the page to take a quarter of the
    time.
    """
  end

  @impl true
  def inputs do
    [
      {"sparse page (invoice, 275 characters)",
       %{
         path: "priv/fixtures/fatura.pdf",
         page: 0,
         whole_page: {0, 0, 612, 792},
         # Title, addresses, items and totals.
         areas: [{0, 0, 612, 90}, {0, 90, 612, 170}, {0, 170, 612, 270}, {0, 270, 612, 792}]
       }},
      {"dense page (book, 2,623 characters)",
       %{
         path: "priv/fixtures/frankenstein-mary-shelley.pdf",
         page: 5,
         whole_page: {0, 0, 612, 792},
         # Nine or ten lines each.
         areas: [{0, 0, 612, 228}, {0, 228, 612, 383}, {0, 383, 612, 555}, {0, 555, 612, 792}]
       }}
    ]
  end

  @impl true
  def jobs do
    %{
      "default" => fn input -> extract(input.path, input.page) end,
      "layout: true" => fn input -> extract(input.path, input.page, layout: true) end,
      "one area" => fn input -> extract(input.path, %{input.page => hd(input.areas)}) end,
      "four areas" => fn input -> extract(input.path, %{input.page => input.areas}) end,
      "whole page as an area" => fn input -> extract(input.path, %{input.page => input.whole_page}) end
    }
  end

  defp extract(path, pages, opts \\ []) do
    {:ok, _text} = PdfExtractor.extract_text(path, pages, [timeout: :infinity] ++ opts)
  end
end
