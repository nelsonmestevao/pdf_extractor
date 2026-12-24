defmodule PdfExtractor.Bench.Suites.Scaling do
  @moduledoc false
  @behaviour PdfExtractor.Bench.Suite

  @book "priv/fixtures/frankenstein-mary-shelley.pdf"

  # The pages of the book with more than 1,500 characters. The other 7 hold little or no text.
  @full_pages [3, 4, 5, 6, 14, 15, 2, 8, 9, 13]

  # The full pages of the book, 10 times over. `setup/0` builds it.
  @long_copy "tmp/bench/scaling-100-pages.pdf"
  @long_copy_pages 100

  @impl true
  def title, do: "Scaling with the number of pages"

  @impl true
  def description do
    """
    Shows how the time grows with the number of pages, and whether to ask for many pages in one call
    or for one page per call.

    The suite uses two files:

    - **The book**: 4 MB and 17 pages. Ten of them are full of text (1,500 to 2,700 characters each).
      The other 7 hold little or no text.
    - **The long copy**: 100 pages, 0.4 MB. It holds the 10 full pages of the book, 10 times over. The
      suite builds it, because the book is too short to show what happens past 10 full pages.

    All inputs but "whole book" use only full pages, so twice the pages means about twice the work.

    **How to read it.** Compare the inputs to see the growth. Compare "one call" with "one call per
    page" within an input to see what it costs to open the file again for each page. That cost depends
    on how many pages the file has, not on its size in MB, because each call lists all the pages of the
    file. It is about 10 ms for the book and 25 ms for the long copy. A full page takes far longer than
    10 ms, so the two ways are close on the book. The gap is wider on the long copy.

    The whole book costs little more than its 10 full pages: the amount of text matters more than the
    number of pages.

    **How to pick a `:timeout`.** The time grows in a straight line. Divide the time of the "100 full
    pages" input by 100 to get the time per page, then divide 5,000 ms by that. At about 70 ms per page
    for text and 120 ms for words, the default timeout of 5 seconds fits roughly 70 full pages of
    text or 40 full pages of words. Stay well below that, or pass a longer `:timeout`: a slower
    machine or denser pages take more time. The server handles one call at a time, and the time
    a call waits for its turn counts towards its timeout too. With one call per page, each page gets
    its own timeout.

    The inputs with 50 and 100 pages take several seconds per call, so they get only one or a few
    samples each. Trust them for the size of the numbers, not for small differences.
    """
  end

  # One call with 100 pages takes longer than any warmup, so a short one keeps the suite quick.
  @impl true
  def options, do: [warmup: 1]

  @impl true
  def setup do
    if !File.exists?(@long_copy), do: build_long_copy()

    # The library skips pages that do not exist, so a short copy would pass as a fast one.
    {:ok, info} = PdfExtractor.extract_page_info(@long_copy, [], timeout: :infinity)
    @long_copy_pages = map_size(info)

    :ok
  end

  @impl true
  def inputs do
    [
      {"1 full page (book)", {@book, Enum.take(@full_pages, 1)}},
      {"2 full pages (book)", {@book, Enum.take(@full_pages, 2)}},
      {"5 full pages (book)", {@book, Enum.take(@full_pages, 5)}},
      {"10 full pages (book)", {@book, @full_pages}},
      {"50 full pages (long copy)", {@long_copy, Enum.to_list(0..49)}},
      {"100 full pages (long copy)", {@long_copy, Enum.to_list(0..99)}},
      {"whole book (17 pages)", {@book, Enum.to_list(0..16)}}
    ]
  end

  @impl true
  def jobs do
    %{
      "extract_text/3, one call" => fn {path, pages} ->
        {:ok, _text} = PdfExtractor.extract_text(path, pages, timeout: :infinity)
      end,
      "extract_text/3, one call per page" => fn {path, pages} ->
        for page <- pages do
          {:ok, _text} = PdfExtractor.extract_text(path, page, timeout: :infinity)
        end
      end,
      "extract_words/3, one call" => fn {path, pages} ->
        {:ok, _words} = PdfExtractor.extract_words(path, pages, timeout: :infinity)
      end
    }
  end

  # pdfplumber installs pypdfium2, which can copy pages from one file to another. The copy gets its
  # final name only when it is complete, so a run that stops halfway leaves nothing to reuse.
  defp build_long_copy do
    File.mkdir_p!(Path.dirname(@long_copy))
    unfinished = @long_copy <> ".unfinished"
    repeats = div(@long_copy_pages, length(@full_pages))

    Pythonx.eval(
      """
      import pypdfium2

      book = pypdfium2.PdfDocument(book_path.decode("utf-8"))
      copy = pypdfium2.PdfDocument.new()
      copy.import_pages(book, pages * repeats)
      copy.save(copy_path.decode("utf-8"))
      """,
      %{"book_path" => @book, "copy_path" => unfinished, "pages" => @full_pages, "repeats" => repeats}
    )

    File.rename!(unfinished, @long_copy)
  end
end
