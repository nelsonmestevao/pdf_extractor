defmodule PdfExtractor.Bench.Suites.Overhead do
  @moduledoc false
  @behaviour PdfExtractor.Bench.Suite

  alias PdfExtractor.PdfPlumber

  @plumber_path "lib/pdf_extractor/pdf_plumber.ex"

  @impl true
  def title, do: "Call overhead"

  @impl true
  def description do
    """
    Measures the fixed cost of a call, and what the way you pass the PDF adds to it. Each table is
    one document: a tiny file, an invoice, the same invoice encrypted with a password, and a book.

    - **What is the least a call can cost?** `extract_metadata/2` opens the file and lays out no
      page. `extract_page_info/3` also reads the size of the first page. Both do little work, so
      most of their time is the cost of opening the document.
    - **File path or binary?** Compare `extract_text/3` with `extract_text_from_binary/3`. Both read
      the first page. The binary is already in memory: the time to read it from disk is not counted.
    - **What does a password cost?** Compare the same row in the two invoice tables. Both files hold
      the same text, but they are stored in different ways: only the plain one packs its objects
      into compressed streams. So the gap is not the cost of decryption alone, and the encrypted
      file can even be faster to open.
    - **What does the server add?** `extract_metadata/2, no server` calls the internal module from
      the calling process. The gap to `extract_metadata/2` is the cost of going through the
      `PdfExtractor` process when it is idle. It does not show the wait when other calls are queued.
    - **What does the Python source cost?** Each call hands its Python source to the interpreter,
      which compiles it once and then runs it again each time. `Python source only` runs the source
      behind the text and page info calls without opening a PDF. It ignores the document, so it
      should be the same in every table.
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
    source = python_source()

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
      end,
      "Python source only" => fn _document ->
        {nil, _globals} = Pythonx.eval(source, %{})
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

  # The library keeps its Python source in private module attributes. Reading them from the file
  # measures the real source without a copy that could go out of date.
  defp python_source do
    {_ast, attributes} =
      @plumber_path
      |> File.read!()
      |> Code.string_to_quoted!()
      |> Macro.prewalk(%{}, fn
        {:@, _, [{name, _, [value]}]} = node, found when is_binary(value) -> {node, Map.put(found, name, value)}
        node, found -> {node, found}
      end)

    Map.fetch!(attributes, :python_prelude) <> Map.fetch!(attributes, :python_extract_code)
  end
end
