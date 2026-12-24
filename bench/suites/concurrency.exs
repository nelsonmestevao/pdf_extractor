defmodule PdfExtractor.Bench.Suites.Concurrency do
  @moduledoc false
  @behaviour PdfExtractor.Bench.Suite

  alias PdfExtractor.PdfPlumber

  @book "priv/fixtures/frankenstein-mary-shelley.pdf"
  # A full page of text, about 2,600 characters.
  @page 5
  # Every caller count below divides this number, so each caller gets the same share.
  @extractions 8
  # One server for each caller, so no caller of the pool waits for a busy server.
  @pool Enum.map(1..8, &:"bench_concurrency_#{&1}")

  @impl true
  def title, do: "Concurrent callers"

  @impl true
  def description do
    """
    Shows what happens when several processes extract text at the same time. Every run does the
    same work: it reads one full page of the book (17 pages, 4 MB) 8 times. The input says how many
    processes share those 8 calls. The time is for all 8 calls, not for one.

    The calls take one of three routes:

    - **one server**: every caller uses the same `PdfExtractor` server, which takes one call at a time.
    - **one server per caller**: each caller has its own server, started with
      `PdfExtractor.start_link(name: ...)`.
    - **no server**: each caller uses the library's internal module to run the Python code
      directly. Compare this with "one server" to see what going through the server adds.

    Compare the same route across caller counts to see if splitting the work saves time.
    Within each table, compare the three routes to see if more servers help. Neither more
    callers nor more servers made the batch faster. All servers in the same BEAM share one
    Python interpreter. Its lock lets only one thread run Python code at a time.

    Each call to a shared server waits for the calls ahead of it. That wait counts towards
    its `:timeout` (5 seconds by default). Allow more time if many processes share a server.
    The suite measures how long the batch takes. It does not show how long a short call waits
    behind a long one.

    **Use one server for all rendering.** This suite measures text extraction. Rendering uses
    PDFium, which is not thread-safe. In a separate test on `main`, almost every call failed
    when four servers rendered PDFs at once. Until the library locks access to PDFium, send
    all render calls to the same server.
    """
  end

  # One run takes most of a second, so the default 5 seconds would give only a few samples.
  @impl true
  def options, do: [warmup: 1, time: 10]

  @impl true
  def setup do
    Enum.each(@pool, fn name -> {:ok, _pid} = PdfExtractor.start_link(name: name) end)
  end

  @impl true
  def teardown, do: Enum.each(@pool, &GenServer.stop/1)

  @impl true
  def inputs do
    [{"1 caller", 1}, {"2 callers", 2}, {"4 callers", 4}, {"8 callers", 8}]
  end

  @impl true
  def jobs do
    %{
      "one server" => &share(&1, fn _caller -> extract(PdfExtractor) end),
      "one server per caller" => &share(&1, fn caller -> extract(Enum.at(@pool, caller)) end),
      "no server" => &share(&1, fn _caller -> extract_directly() end)
    }
  end

  # Splits the extractions between the callers and waits until all of them finish.
  defp share(callers, extract) do
    0..(callers - 1)
    |> Enum.map(fn caller ->
      Task.async(fn -> for _call <- 1..div(@extractions, callers), do: extract.(caller) end)
    end)
    |> Task.await_many(:infinity)
  end

  defp extract(server) do
    {:ok, %{@page => _text}} = PdfExtractor.extract_text(@book, @page, name: server, timeout: :infinity)
  end

  # Raises on failure, so an error cannot pass as a fast success.
  defp extract_directly do
    %{@page => _text} = PdfPlumber.extract_text(@book, @page, %{layout: false, password: nil})
  end
end
