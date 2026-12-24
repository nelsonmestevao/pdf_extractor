defmodule PdfExtractor.Bench.Suites.Structured do
  @moduledoc false
  @behaviour PdfExtractor.Bench.Suite

  @invoice {"priv/fixtures/fatura.pdf", 0}
  @prose {"priv/fixtures/frankenstein-mary-shelley.pdf", 6}

  @text_strategies [vertical_strategy: :text, horizontal_strategy: :text]

  @impl true
  def title, do: "Kinds of extraction"

  @impl true
  def description do
    """
    This suite compares the time it takes to extract text, words, tables and page info.
    Each call opens the file and reads the same page for a given input. Both word jobs return
    the position of each word. One also returns its font.

    Compare each median with `extract_text/3` on the same page. To see what font details
    add, compare the two `extract_words/3` rows. Each time includes finding the data and
    turning it into Elixir values. The suite does not time those steps on their own.
    `extract_page_info/3` reads the page size without laying out the text.

    The `:lines` and `:text` strategies can return different tables. Before timing the calls,
    the suite checks how many tables each strategy finds and how many rows and columns each
    table has.

    - **Invoice**: the first page of `fatura.pdf`, with 52 words and a table. The default `:lines`
      strategies find one table with one row, the header, because the rows below it have no drawn
      borders. The `:text` strategies find those rows too, but in one table of 23 rows and 6
      columns that also takes in the text above the table.
    - **Prose**: the seventh page of `frankenstein-mary-shelley.pdf`, the page with the most words
      in the book (484). It has no table. The `:lines` strategies find nothing. The `:text`
      strategies mistake the prose for one table of 37 rows and 7 columns. The time includes
      the work of returning that table.
    """
  end

  @impl true
  def inputs do
    [
      {"invoice page (52 words, 1 table)", @invoice},
      {"prose page (484 words, no table)", @prose}
    ]
  end

  @impl true
  def jobs do
    %{
      "extract_text/3" => fn {path, page} ->
        {:ok, _text} = PdfExtractor.extract_text(path, page, timeout: :infinity)
      end,
      "extract_words/3" => fn {path, page} ->
        {:ok, _words} = PdfExtractor.extract_words(path, page, timeout: :infinity)
      end,
      "extract_words/3 (font: true)" => fn {path, page} ->
        {:ok, _words} = PdfExtractor.extract_words(path, page, font: true, timeout: :infinity)
      end,
      "extract_tables/3 (:lines, default)" => fn {path, page} ->
        {:ok, _tables} = PdfExtractor.extract_tables(path, page, timeout: :infinity)
      end,
      "extract_tables/3 (:text)" => fn {path, page} ->
        {:ok, _tables} = PdfExtractor.extract_tables(path, page, [timeout: :infinity] ++ @text_strategies)
      end,
      "extract_page_info/3" => fn {path, page} ->
        {:ok, _info} = PdfExtractor.extract_page_info(path, page, timeout: :infinity)
      end
    }
  end

  # Stops the suite if the tables found are no longer the ones the description talks about.
  @impl true
  def setup do
    [{1, 4}] = table_sizes(@invoice, [])
    [{23, 6}] = table_sizes(@invoice, @text_strategies)
    [] = table_sizes(@prose, [])
    [{37, 7}] = table_sizes(@prose, @text_strategies)

    :ok
  end

  defp table_sizes({path, page}, opts) do
    {:ok, %{^page => tables}} = PdfExtractor.extract_tables(path, page, [timeout: :infinity] ++ opts)

    Enum.map(tables, fn %{rows: [first_row | _] = rows} -> {length(rows), length(first_row)} end)
  end
end
