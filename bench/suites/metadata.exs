defmodule PdfExtractor.Bench.Suites.Metadata do
  @moduledoc false
  @behaviour PdfExtractor.Bench.Suite

  @impl true
  def title, do: "Metadata"

  @impl true
  def description do
    """
    Reads the metadata of a document. This does not lay out any page, so it shows the fixed cost of
    a call: crossing into Python and opening the file.
    """
  end

  @impl true
  def inputs do
    [
      {"invoice (2 pages, 40 KB)", "priv/fixtures/fatura.pdf"},
      {"book (4 MB)", "priv/fixtures/frankenstein-mary-shelley.pdf"}
    ]
  end

  @impl true
  def jobs do
    %{
      "extract_metadata/2" => fn path -> {:ok, _metadata} = PdfExtractor.extract_metadata(path, timeout: :infinity) end
    }
  end
end
