defmodule PdfExtractor.Bench.Suites.Overhead do
  @moduledoc false
  @behaviour PdfExtractor.Bench.Suite

  alias PdfExtractor.PdfPlumber

  @impl true
  def title, do: "Call overhead"

  @impl true
  def description do
    """
    Times small calls and compares a file path with a binary. Each table covers one file.
    The suite uses a tiny PDF, an invoice, a copy of the invoice with a password and a book.

    - **How much time does a small job take?** `extract_metadata/2` opens the file without laying
      out a page. `extract_page_info/3` reads the size of the first page. Neither job times the
      work of opening the file on its own.
    - **File path or binary?** Compare `extract_text/3` with `extract_text_from_binary/3`. Both read
      the first page. The suite reads the binary from disk before the clock starts. Each call
      copies it into Python.
    - **What does a password cost?** Compare the same row in the two invoice tables. Both files
      hold the same text, but only the plain one packs its objects into compressed streams.
      The gap cannot tell you how much time decryption alone takes.
    - **How much time does the server add?** `extract_metadata/2` checks the options and sends
      a request to an idle server. The "no server" job calls the internal module directly.
      The gap includes the option checks as well as the trip to the server and back. Neither
      job waits behind other calls.

    Pythonx compiles the Python code once and reuses it. In a separate check, running the
    source again without opening a PDF took well under 0.1 ms.
    """
  end

  @impl true
  def inputs do
    [
      {"tiny file (1 page, 1 KB)", document("actual-text.pdf")},
      {"invoice (2 pages, 40 KB)", document("fatura.pdf")},
      {"encrypted invoice (2 pages, 45 KB)", document("fatura-encrypted.pdf", "secret")},
      {"book (17 pages, 4 MB)", document("frankenstein-mary-shelley.pdf")}
    ]
  end

  @impl true
  def jobs do
    %{
      "extract_metadata/2" => fn %{path: path, opts: opts} ->
        {:ok, _metadata} = PdfExtractor.extract_metadata(path, opts)
      end,
      "extract_metadata/2, no server" => fn %{path: path, password: password} ->
        %{} = PdfPlumber.extract_metadata(path, %{password: password})
      end,
      "extract_page_info/3" => fn %{path: path, opts: opts} ->
        {:ok, %{0 => _info}} = PdfExtractor.extract_page_info(path, 0, opts)
      end,
      "extract_text/3 (file path)" => fn %{path: path, opts: opts} ->
        {:ok, %{0 => _text}} = PdfExtractor.extract_text(path, 0, opts)
      end,
      "extract_text_from_binary/3" => fn %{binary: binary, opts: opts} ->
        {:ok, %{0 => _text}} = PdfExtractor.extract_text_from_binary(binary, 0, opts)
      end
    }
  end

  defp document(name, password \\ nil) do
    path = Path.join("priv/fixtures", name)

    %{
      path: path,
      binary: File.read!(path),
      password: password,
      opts: [timeout: :infinity, password: password]
    }
  end
end
