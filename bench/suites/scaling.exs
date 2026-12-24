defmodule PdfExtractor.Bench.Suites.Scaling do
  @moduledoc false
  @behaviour PdfExtractor.Bench.Suite

  @book "priv/fixtures/frankenstein-mary-shelley.pdf"

  # The pages of the book with more than 1,500 characters. The other 7 hold little or no text.
  @full_pages [3, 4, 5, 6, 14, 15, 2, 8, 9, 13]

  # The full pages of the book, 10 times over. `setup/0` builds it. The name lists the pages, so a
  # change of `@full_pages` builds a new file.
  @long_copy_pages 100
  @long_copy "tmp/bench/scaling-#{@long_copy_pages}-pages-of-#{Enum.join(@full_pages, "-")}.pdf"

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

    Compare "whole book" with "10 full pages" in the rows for one call. Including the 7 pages
    with little or no text made no measurable difference for either text or words.

    **One call or one per page?** Compare the two `extract_text/3` rows for the same input.
    On the book's 10 full pages, we found no measurable difference. On all 100 pages of the long
    copy, one call per page took about 45% longer. The suite times the whole job, including each
    call to open the file.

    **How many pages fit in one call?** Divide the median for one call by the number of pages.
    For 50 and 100 full pages, that gives about 53 to 55 ms per page for text and about 80 to
    85 ms for words. Divide the default `:timeout` of 5,000 ms by those rates. That gives about
    92 to 94 pages of text or about 59 to 63 pages of words on this machine.

    Treat these as rough estimates. The suite uses `timeout: :infinity` and measures each
    scenario for 20 seconds. That gives about 2 to 4 samples for the longest jobs. Use smaller
    batches or set a longer `:timeout` to allow for slower pages. Each call gets its own timeout,
    which includes time spent waiting for the server.
    """
  end

  # One call with 100 pages takes several seconds. It needs a long run to get more than one sample,
  # and it takes longer than any warmup, so a short one is enough.
  @impl true
  def options, do: [warmup: 1, time: 20]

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
