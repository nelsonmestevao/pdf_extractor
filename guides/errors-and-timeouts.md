# Errors and timeouts

When you ask for one page, match on its number as well as `:ok`. The
server can return a map that leaves out the page you asked for.
Try this with PdfExtractor [running](getting-started.md) and the
[one-page sample](https://raw.githubusercontent.com/nelsonmestevao/pdf_extractor/v0.11.0/priv/fixtures/actual-text.pdf).

```elixir
read_page = fn path, page ->
  case PdfExtractor.extract_text(path, page) do
    {:ok, %{^page => text}} -> text
    {:ok, _pages} -> :page_missing
    {:error, %Pythonx.Error{}} -> :cannot_read_pdf
    {:error, error} -> {:error, error}
  end
end

file = "priv/fixtures/actual-text.pdf"
{read_page.(file, 0), read_page.(file, 1), read_page.("missing.pdf", 0)}
# {"Total: 42\nPaid", :page_missing, :cannot_read_pdf}
```

The helper chooses the atoms `:page_missing` and `:cannot_read_pdf`.
Bad options can raise an exception, and a timeout can exit the caller.
Neither reaches a branch of this `case`.

## Open a PDF with a password

Pass `:password` as a string. All extraction and rendering functions
accept it. The default is `nil`. Other types raise `ArgumentError`.

The password for the [sample invoice](https://raw.githubusercontent.com/nelsonmestevao/pdf_extractor/v0.11.0/priv/fixtures/fatura-encrypted.pdf)
is the word `secret`. Set the `PDF_PASSWORD` environment variable to that
word before you start IEx.

```elixir
locked = "priv/fixtures/fatura-encrypted.pdf"
area = %{0 => {0, 0, 300, 200}}
password = System.fetch_env!("PDF_PASSWORD")
PdfExtractor.extract_text(locked, area, password: password)
# {:ok, %{0 => "Text Example Bill\nProjeto de lei para:\nElixir Company"}}
```

## Match file and password errors

A missing password and a wrong one both return `{:error, %Pythonx.Error{}}`.
A missing file and a file that isn't a PDF match the same pattern.
To see why a call failed, read the last line of the Python traceback.
The second call reverses the sample password to try a wrong one.

```elixir
wrong_password = String.reverse(password)

for result <- [
      PdfExtractor.extract_text(locked, 0),
      PdfExtractor.extract_text(locked, 0, password: wrong_password),
      PdfExtractor.extract_text("missing.pdf", 0),
      PdfExtractor.extract_text("README.md", 0)
    ] do
  {:error, %Pythonx.Error{lines: lines}} = result
  lines |> List.last() |> String.trim()
end
# [
#   "pdfplumber.utils.exceptions.PdfminerException: PDFPasswordIncorrect",
#   "pdfplumber.utils.exceptions.PdfminerException: PDFPasswordIncorrect",
#   "FileNotFoundError: [Errno 2] No such file or directory: 'missing.pdf'",
#   "pdfplumber.utils.exceptions.PdfminerException: No /Root object! - Is this really a PDF?"
# ]
```

Use the messages for diagnosis. Their wording can change across versions.
`Exception.message/1` gives the full traceback.

## Repair a damaged PDF

Some files are damaged, or written in a way that pdfplumber cannot
read. [Ghostscript](https://www.ghostscript.com) can often read them
and write a clean copy. Pass `repair: true` to read that copy.

```elixir
PdfExtractor.extract_text("priv/fixtures/fatura.pdf", %{0 => {0, 110, 300, 160}}, repair: true)
# {:ok, %{0 => "Projeto de lei para:\nElixir Company"}}
```

Every function takes the option. The machine that runs the server must
have Ghostscript. Without it, the call returns an error.

```elixir
{:error, %Pythonx.Error{} = error} =
  PdfExtractor.extract_text("priv/fixtures/fatura.pdf", 0, repair: true)

error.lines |> List.last() |> String.split("\n") |> hd()
# "Exception: Cannot find Ghostscript, which is required for repairs."
```

Pass `:gs_path` if the program is not on the `PATH`.

A repair costs time. Ghostscript reads and writes the whole document
for each call, even when you ask for one page. Try the plain call first
and repair only when it fails.

```elixir
read = fn file ->
  with {:error, _exception} <- PdfExtractor.extract_text(file) do
    PdfExtractor.extract_text(file, [], repair: true, timeout: 60_000)
  end
end
```

Know these limits before you use it on files from strangers.

- Ghostscript runs as its own program. The
  [memory limits](deployment.md#limit-memory-use) do not cover what it
  reads.
- It gets the `:password` on its command line, where other users of the
  machine may see it.
- A copy can differ from the file. Its metadata has new dates and names
  Ghostscript as the producer. The `:ebook` and `:screen` values of
  `:repair_setting` shrink images.

## Check the page number

The sample has one page. PdfExtractor skips numbers outside the range
and keeps valid pages under their own keys.

```elixir
PdfExtractor.extract_text(file, 1)
# {:ok, %{}}

PdfExtractor.extract_text(file, [-1, 0, 1])
# {:ok, %{0 => "Total: 42\nPaid"}}
```

A string such as `"0"` is a different case. The server returns an exception
in the error tuple. You can match on its type.

```elixir
{:error, %FunctionClauseError{} = error} = PdfExtractor.extract_text(file, "0")
{error.module, error.function, error.arity}
# {PdfExtractor.PdfPlumber, :normalize_pages, 1}
```

## Handle bad options

An unknown option or an invalid `:layout` value raises `ArgumentError`
in the caller before it sends the request. Use `rescue` if you need to
handle that exception.

```elixir
try do
  PdfExtractor.extract_text(file, 0, layout: "yes")
rescue
  error in ArgumentError -> Exception.message(error)
end
# "expected :layout to be a boolean, got: \"yes\""
```

For example, `font: true` belongs to `PdfExtractor.extract_words/3`.
Passing it to `PdfExtractor.extract_text/3` raises `ArgumentError`.

## Set a time limit

`:timeout` sets how long the caller waits. It defaults to `5_000`
milliseconds. Allow more time for large files or a busy server.

```elixir
PdfExtractor.extract_text(file, 0, timeout: 30_000)
# {:ok, %{0 => "Total: 42\nPaid"}}
```

Give the wait in whole milliseconds, or use `:infinity` to wait without a limit.
A negative timeout raises `FunctionClauseError` in `GenServer.call/3`.

If time runs out, the caller exits. Use `catch` to match the exit reason.
This example sets the wait to zero to trigger it and returns the reason
so you can see its shape.

```elixir
try do
  PdfExtractor.extract_text(file, 0, timeout: 0)
catch
  :exit, {:timeout, {GenServer, :call, _}} = reason -> reason
end
# {:timeout,
#  {GenServer, :call,
#   [PdfExtractor, {:extract_text, ["priv/fixtures/actual-text.pdf", 0, options],
#     deadline}, 0]}}
```

Here `options` stands for the map of options and `deadline` for a number
the server uses to skip late requests. The map wraps the password in a
function, so the reason never holds it.

The wait includes time in the queue behind other requests. The server
skips a request that is still queued when its time runs out, unless it
comes from another node. It finishes a request that has already started,
so a retry can run the same work twice. Avoid logging the full exit
reason. It can include the PDF bytes.

## Choose a server

Calls go to the server registered as `PdfExtractor` by default. If you
start one under a different name, pass that name or its PID in `:name`.

```elixir
{:ok, pid} = PdfExtractor.start_link(name: :invoices)
PdfExtractor.extract_text(file, 0, name: :invoices)
# {:ok, %{0 => "Total: 42\nPaid"}}

PdfExtractor.extract_text(file, 0, name: pid)
# {:ok, %{0 => "Total: 42\nPaid"}}
```

If no server has that name, the exit reason starts with `:noproc`.

```elixir
try do
  PdfExtractor.extract_text(file, 0, name: :missing_pdf)
catch
  :exit, {:noproc, {GenServer, :call, _}} -> :noproc
end
# :noproc
```
