# Getting started

Read the first page of a PDF from a file or from bytes you already have
in memory. Both calls return the same page map.

## Install PdfExtractor

Copy the `pdf_extractor` dependency line from the README's
[Installation section](../README.md#installation) into the list that
`deps/0` returns in `mix.exs`. Run `mix deps.get` from your project root.

## Start the server

Add `PdfExtractor` to your application's list of children, before any
child that reads PDFs on startup. A minimal `MyApp.Application` starts
its supervisor like this.

```elixir
def start(_type, _args) do
  children = [PdfExtractor]
  Supervisor.start_link(children, strategy: :one_for_one, name: MyApp.Supervisor)
end
```

The first start needs internet access and a writable cache. Pythonx
downloads uv, a Python package manager. uv installs Python, pdfplumber
and its dependencies. The supervisor waits for setup to finish.
Later starts reuse the cached files.
See [Deployment](deployment.md) if your app must start offline.

Run `iex -S mix` to start your app. If you're trying the examples in
the PdfExtractor repository itself, call `PdfExtractor.start_link()`
once in IEx. Skip that call if your supervisor already starts the server.

## Read a file

The examples use the repository's [sample PDF](https://raw.githubusercontent.com/nelsonmestevao/pdf_extractor/main/priv/fixtures/actual-text.pdf).
In your own project, save it as `priv/fixtures/actual-text.pdf` or change
the path below.

```elixir
file = "priv/fixtures/actual-text.pdf"
PdfExtractor.extract_text(file, 0)
# {:ok, %{0 => "Total: 42\nPaid"}}
```

On success, `PdfExtractor.extract_text/3` returns `{:ok, pages}`.
The map uses zero-based page numbers as keys. Page `0` is the first
page, even if the PDF labels it “1”. Omit the page number to read
every page.

```elixir
{:ok, pages} = PdfExtractor.extract_text(file)
pages[0]
# "Total: 42\nPaid"
```

## Read a download or upload

Pass the raw PDF bytes to `PdfExtractor.extract_text_from_binary/3`.
Here `File.read!/1` supplies the bytes. In your app, use the body of
an HTTP response or the contents of an upload. You can skip writing
a temporary file.

```elixir
pdf = File.read!(file)
PdfExtractor.extract_text_from_binary(pdf, 0)
# {:ok, %{0 => "Total: 42\nPaid"}}
```

See [Pages and areas](pages-and-areas.md) to read a field from an invoice
or [Errors and timeouts](errors-and-timeouts.md) to handle failed calls.
