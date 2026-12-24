defmodule PdfExtractor do
  @moduledoc "README.md"
             |> File.read!()
             |> String.split("\n\n")
             |> tl()
             |> tl()
             |> Enum.join("\n\n")
  use GenServer

  @external_resource "README.md"

  @default_timeout 5_000
  @table_strategies [:lines, :lines_strict, :text]
  @table_defaults [vertical_strategy: :lines, horizontal_strategy: :lines]
  @render_defaults [width: nil, resolution: nil, antialias: false]

  @typedoc "A page number. The first page is `0`."
  @type page :: non_neg_integer()

  @typedoc """
  A bounding box, `{left, top, right, bottom}`, in PDF points measured from the top left corner of
  the page. The edges can be integers or floats.
  """
  @type area :: {number(), number(), number(), number()}

  @typedoc """
  The pages to read: one page, a list of pages, or a map from each page to an area or a list of areas.
  An empty list means all pages. In a map, `nil` means the whole page.
  """
  @type pages :: page() | [page()] | %{optional(page()) => area() | [area()] | nil}

  @typedoc """
  A word and the edges of its bounding box in PDF points. The font keys are there only with
  `font: true`.
  """
  @type word :: %{
          required(:text) => String.t(),
          required(:left) => float(),
          required(:right) => float(),
          required(:top) => float(),
          required(:bottom) => float(),
          optional(:font_name) => String.t(),
          optional(:font_size) => float()
        }

  @typedoc "A table: its rows of cells, and the edges of its bounding box in PDF points."
  @type table :: %{
          rows: [[String.t() | nil]],
          left: float(),
          right: float(),
          top: float(),
          bottom: float()
        }

  @typedoc "The size and edges of a page in PDF points, and its rotation in degrees."
  @type page_info :: %{
          width: float(),
          height: float(),
          rotation: 0 | 90 | 180 | 270,
          left: float(),
          top: float(),
          right: float(),
          bottom: float()
        }

  @typedoc "How to find the edges of the tables."
  @type table_strategy :: :lines | :lines_strict | :text

  @typedoc "An option of `start_link/1`."
  @type start_option :: {:name, GenServer.name()}

  @typedoc "An option that every extraction function accepts."
  @type option ::
          {:timeout, timeout()} | {:name, GenServer.server()} | {:password, String.t() | nil}

  @typedoc "An option of `extract_text/3` and `extract_text_from_binary/3`."
  @type text_option :: option() | {:layout, boolean()}

  @typedoc "An option of `extract_words/3` and `extract_words_from_binary/3`."
  @type word_option :: option() | {:font, boolean()}

  @typedoc "An option of `extract_tables/3` and `extract_tables_from_binary/3`."
  @type table_option ::
          option()
          | {:vertical_strategy, table_strategy()}
          | {:horizontal_strategy, table_strategy()}

  @typedoc "An option of `render_pages/3` and `render_pages_from_binary/3`."
  @type render_option ::
          option()
          | {:width, pos_integer() | nil}
          | {:resolution, number() | nil}
          | {:antialias, boolean()}

  @typedoc """
  The result of an extraction: a map from each page to its value, or an error. When a page was given
  a list of areas, its value is a list with one item for each area.
  """
  @type result(value) :: {:ok, %{optional(page()) => value | [value]}} | {:error, Exception.t()}

  # Client

  @spec start_link([start_option()]) :: GenServer.on_start()
  def start_link(opts \\ []) do
    opts = Keyword.validate!(opts, name: __MODULE__)
    GenServer.start_link(__MODULE__, [], name: opts[:name])
  end

  @doc """
  Returns a specification to start a server under a supervisor.

  The child id is the `:name` of the server, or `PdfExtractor` without one, so servers with different
  names can run under one supervisor.
  """
  @spec child_spec([start_option()]) :: Supervisor.child_spec()
  def child_spec(opts) do
    opts |> super() |> Supervisor.child_spec(id: opts[:name] || __MODULE__)
  end

  @doc ~S"""
  Extracts text from PDF pages.

  It supports extracting from single pages, multiple pages, and specific areas within pages.

  ## Page Numbers

  - **Integer**: Extract from single page (e.g., `0` for first page)
  - **List**: Extract from multiple pages (e.g., `[0, 1, 2]`)
  - **Empty list** `[]`: Extract from all pages (default)

  ## Areas Format

  Areas are specified as a map where keys are page numbers and values are bounding boxes:

  - **Single area**: `%{0 => {x0, y0, x1, y1}}`
  - **Multiple areas**: `%{0 => [{x0, y0, x1, y1}, {x2, y2, x3, y3}]}`
  - **Mixed**: `%{0 => {x0, y0, x1, y1}, 1 => [{x2, y2, x3, y3}, {x4, y4, x5, y5}]}`
  - **Empty map** `%{}`: Extract nothing, the result is `{:ok, %{}}`

  An area can cross the edge of the page. Images are cut to the page. Text, words and tables include
  everything inside the area, even what is drawn off the page. An area fully outside the page returns
  an error.

  ## Options

  All extraction functions accept these options:

  - `:timeout` - how long to wait for the answer, in milliseconds or `:infinity` (default:
    `#{@default_timeout}`). It includes the time the request waits behind other requests. When it
    runs out, the calling process exits, as with `GenServer.call/3`. A request that has not started
    by then is skipped, unless it comes from another node. A request that has already started is not
    stopped: the server finishes it before it takes the next one
  - `:name` - name or PID of the server to call (default: `PdfExtractor`)
  - `:password` - the password of an encrypted PDF. Without it, or with a wrong one, extraction
    returns an error (default: `nil`)

  `extract_text/3` and `extract_text_from_binary/3` also accept:

  - `:layout` - when `true`, keeps the position of the text on the page by padding it with spaces
    and blank lines, so columns stay aligned. Useful for statements and tables that the default
    extraction flattens into single lines (default: `false`)

  ## Examples

    Extract text from all pages.

      iex> PdfExtractor.extract_text("priv/fixtures/fatura.pdf")
      {:ok,
       %{
         0 =>
           "Text Example Bill FATURA\n# 2025010002\nData: Jun 21, 2025\nProjeto de lei para:\nSaldo devedor: 1 525,59 €\nElixir Company\nItem Quantidade Avaliar Quantia\nTrabalho 1 1 500,00 € 1 500,00 €\nMais trabalho 1 25,59 € 25,59 €\nSubtotal: 1 525,59 €\nImposto (0%): 0,00 €\nTotal: 1 525,59 €",
         1 =>
           "✂\nReceipt Payment part Account / Payable to\nCH4431999123000889012\n✂\nMax Muster & Söhne\nAccount / Payable to\nCH4431999123000889012 Musterstrasse 123\nMax Muster & Söhne 8000 Seldwyla\nMusterstrasse 123\n8000 Seldwyla\nReference\n210000000003139471430009017\nReference\n210000000003139471430009017\nAdditional information\nBestellung vom 15.10.2020\nPayable by (name/address)\nSimon Muster\nPayable by (name/address)\nMusterstrasse 1\nCurrency Amount\nSimon Muster\n8000 Seldwyla\nCHF 1 949.75 Musterstrasse 1\n8000 Seldwyla\nCurrency Amount\nCHF 1 949.75\nAcceptance point"
       }}

    Extract text from only some pages.

      iex> PdfExtractor.extract_text("priv/fixtures/fatura.pdf", [0])
      {:ok,
       %{
         0 =>
           "Text Example Bill FATURA\n# 2025010002\nData: Jun 21, 2025\nProjeto de lei para:\nSaldo devedor: 1 525,59 €\nElixir Company\nItem Quantidade Avaliar Quantia\nTrabalho 1 1 500,00 € 1 500,00 €\nMais trabalho 1 25,59 € 25,59 €\nSubtotal: 1 525,59 €\nImposto (0%): 0,00 €\nTotal: 1 525,59 €"
       }}

    Extract only the titles in the book.

      iex> PdfExtractor.extract_text("priv/fixtures/frankenstein-mary-shelley.pdf", %{
      ...>   1 => {0, 0, 612, 190},
      ...>   2 => {0, 0, 612, 190},
      ...>   8 => {0, 0, 612, 190},
      ...>   12 => {0, 0, 612, 190},
      ...>   13 => {0, 0, 612, 190}
      ...> })
      {:ok,
       %{
         1 => "Frankenstein",
         2 => "Introduction",
         8 => "Preface",
         12 => "Frankenstein",
         13 => "Letter I"
       }}

    Extract multiple areas from a single page.

      iex> PdfExtractor.extract_text("priv/fixtures/frankenstein-mary-shelley.pdf", %{
      ...>   13 => [{0, 200, 600, 300}, {0, 400, 612, 440}]
      ...> })
      {:ok,
       %{
         13 => [
           "To Mrs. Saville, England.\nSt. Petersburgh, Dec. 11th, 17 —.",
           "I am already far north of London; and as I walk in the streets of\nPetersburgh, I feel a cold northern breeze play upon my cheeks, which"
         ]
       }}

    Extract with a custom timeout for large files.

      iex> PdfExtractor.extract_text("priv/fixtures/frankenstein-mary-shelley.pdf", 11,
      ...>   timeout: 30_000
      ...> )
      {:ok,
       %{
         11 =>
           "“Did I request thee, Maker, from my clay\nTo mould me Man, did I solicit thee\nFrom darkness to promote me?”\nP L , X, 743 – 45\nARADISE OST"
       }}

    Open an encrypted file with its password.

      iex> PdfExtractor.extract_text("priv/fixtures/fatura-encrypted.pdf", %{0 => {0, 0, 300, 200}},
      ...>   password: "secret"
      ...> )
      {:ok, %{0 => "Text Example Bill\nProjeto de lei para:\nElixir Company"}}

    Keep the layout of the page so the columns of a table stay aligned.

      iex> PdfExtractor.extract_text("priv/fixtures/fatura.pdf", %{0 => {0, 220, 595, 250}})
      {:ok, %{0 => "Trabalho 1 1 500,00 € 1 500,00 €\nMais trabalho 1 25,59 € 25,59 €"}}

      iex> PdfExtractor.extract_text("priv/fixtures/fatura.pdf", %{0 => {0, 220, 595, 250}},
      ...>   layout: true
      ...> )
      {:ok,
       %{
         0 =>
           "      Trabalho                                     1          1 500,00 € 1 500,00 €\n      Mais trabalho                                1            25,59 €   25,59 € "
       }}

  """
  @spec extract_text(file_path :: String.t(), pages(), [text_option()]) :: result(String.t())
  def extract_text(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name, layout: layout, password: password} =
      validate_opts!(opts, layout: false)

    call(name, :extract_text, [file_path, pages, %{layout: layout, password: password}], timeout)
  end

  @doc ~S"""
  Extracts text from PDF binary data. See `extract_text/2` for details on how to specify pages, areas, and options.

  This function allows you to extract text from PDF data that's already in memory,
  such as data downloaded from a URL or received via an API. This avoids the need
  to write the PDF to the filesystem.

  ## Examples

    Extract text from all pages.

      iex> content = File.read!("priv/fixtures/fatura.pdf")
      ...> PdfExtractor.extract_text_from_binary(content)
      {:ok,
       %{
         0 =>
           "Text Example Bill FATURA\n# 2025010002\nData: Jun 21, 2025\nProjeto de lei para:\nSaldo devedor: 1 525,59 €\nElixir Company\nItem Quantidade Avaliar Quantia\nTrabalho 1 1 500,00 € 1 500,00 €\nMais trabalho 1 25,59 € 25,59 €\nSubtotal: 1 525,59 €\nImposto (0%): 0,00 €\nTotal: 1 525,59 €",
         1 =>
           "✂\nReceipt Payment part Account / Payable to\nCH4431999123000889012\n✂\nMax Muster & Söhne\nAccount / Payable to\nCH4431999123000889012 Musterstrasse 123\nMax Muster & Söhne 8000 Seldwyla\nMusterstrasse 123\n8000 Seldwyla\nReference\n210000000003139471430009017\nReference\n210000000003139471430009017\nAdditional information\nBestellung vom 15.10.2020\nPayable by (name/address)\nSimon Muster\nPayable by (name/address)\nMusterstrasse 1\nCurrency Amount\nSimon Muster\n8000 Seldwyla\nCHF 1 949.75 Musterstrasse 1\n8000 Seldwyla\nCurrency Amount\nCHF 1 949.75\nAcceptance point"
       }}

    Extract text from only some pages.

      iex> content = File.read!("priv/fixtures/fatura.pdf")
      ...> PdfExtractor.extract_text_from_binary(content, [0])
      {:ok,
       %{
         0 =>
           "Text Example Bill FATURA\n# 2025010002\nData: Jun 21, 2025\nProjeto de lei para:\nSaldo devedor: 1 525,59 €\nElixir Company\nItem Quantidade Avaliar Quantia\nTrabalho 1 1 500,00 € 1 500,00 €\nMais trabalho 1 25,59 € 25,59 €\nSubtotal: 1 525,59 €\nImposto (0%): 0,00 €\nTotal: 1 525,59 €"
       }}

    Extract only the titles in the book.

      iex> content = File.read!("priv/fixtures/frankenstein-mary-shelley.pdf")
      ...>
      ...> PdfExtractor.extract_text_from_binary(content, %{
      ...>   1 => {0, 0, 612, 190},
      ...>   2 => {0, 0, 612, 190},
      ...>   8 => {0, 0, 612, 190},
      ...>   12 => {0, 0, 612, 190},
      ...>   13 => {0, 0, 612, 190}
      ...> })
      {:ok,
       %{
         1 => "Frankenstein",
         2 => "Introduction",
         8 => "Preface",
         12 => "Frankenstein",
         13 => "Letter I"
       }}

    Extract multiple areas from a single page.

      iex> content = File.read!("priv/fixtures/frankenstein-mary-shelley.pdf")
      ...>
      ...> PdfExtractor.extract_text_from_binary(content, %{
      ...>   13 => [{0, 200, 600, 300}, {0, 400, 612, 440}]
      ...> })
      {:ok,
       %{
         13 => [
           "To Mrs. Saville, England.\nSt. Petersburgh, Dec. 11th, 17 —.",
           "I am already far north of London; and as I walk in the streets of\nPetersburgh, I feel a cold northern breeze play upon my cheeks, which"
         ]
       }}

  """
  @spec extract_text_from_binary(binary(), pages(), [text_option()]) :: result(String.t())
  def extract_text_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name, layout: layout, password: password} =
      validate_opts!(opts, layout: false)

    call(
      name,
      :extract_text_from_binary,
      [binary, pages, %{layout: layout, password: password}],
      timeout
    )
  end

  @doc """
  Extracts words from PDF pages together with their position on the page.

  Each word is a map with its `:text` and the edges of its bounding box, `:left`, `:right`, `:top` and
  `:bottom`, in PDF points measured from the top left corner of the page. Words come in the order
  `pdfplumber` reads them, which is the same order `extract_text/3` uses to build its text.

  See `extract_text/3` for details on how to specify pages, areas, and options.

  ## Options

  Besides `:timeout`, `:name` and `:password`, this function accepts:

  - `:font` - when `true`, adds the `:font_name` and `:font_size` of each word. The subset tag that
    PDFs prepend to the names of embedded fonts, such as `ABCDEF+`, is removed. A word written in
    more than one font is split where the font changes (default: `false`)

  ## Examples

    Extract the words of a single page.

      iex> {:ok, %{0 => words}} = PdfExtractor.extract_words("priv/fixtures/fatura.pdf", 0)
      ...> Enum.take(words, 3)
      [
        %{
          text: "Text",
          left: 48.0,
          right: 67.99875,
          top: 26.64224999999999,
          bottom: 36.39224999999999
        },
        %{
          text: "Example",
          left: 70.734375,
          right: 110.757,
          top: 26.64224999999999,
          bottom: 36.39224999999999
        },
        %{
          text: "Bill",
          left: 113.49609375,
          right: 128.63240625,
          top: 26.64224999999999,
          bottom: 36.39224999999999
        }
      ]

    Extract only the words inside an area.

      iex> PdfExtractor.extract_words("priv/fixtures/frankenstein-mary-shelley.pdf", %{
      ...>   1 => {0, 0, 612, 190}
      ...> })
      {:ok,
       %{
         1 => [
           %{
             text: "Frankenstein",
             left: 76.99218429199217,
             right: 177.95707306012164,
             top: 102.2249957406251,
             bottom: 132.22499449062502
           }
         ]
       }}

    Get the font of each word to tell headings from body text.

      iex> PdfExtractor.extract_words(
      ...>   "priv/fixtures/frankenstein-mary-shelley.pdf",
      ...>   %{
      ...>     1 => {0, 0, 612, 190}
      ...>   },
      ...>   font: true
      ...> )
      {:ok,
       %{
         1 => [
           %{
             text: "Frankenstein",
             left: 76.99218429199217,
             right: 177.95707306012164,
             top: 102.2249957406251,
             bottom: 132.22499449062502,
             font_name: "LeagueGothic-Regular",
             font_size: 29.999998749999918
           }
         ]
       }}

  """
  @spec extract_words(file_path :: String.t(), pages(), [word_option()]) :: result([word()])
  def extract_words(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name, password: password, font: font} =
      validate_opts!(opts, font: false)

    call(name, :extract_words, [file_path, pages, %{password: password, font: font}], timeout)
  end

  @doc """
  Extracts words from PDF binary data. See `extract_words/3` for the shape of each word and `extract_text/3`
  for details on how to specify pages, areas, and options.

  ## Examples

    Extract only the words inside an area.

      iex> content = File.read!("priv/fixtures/frankenstein-mary-shelley.pdf")
      ...> PdfExtractor.extract_words_from_binary(content, %{1 => {0, 0, 612, 190}})
      {:ok,
       %{
         1 => [
           %{
             text: "Frankenstein",
             left: 76.99218429199217,
             right: 177.95707306012164,
             top: 102.2249957406251,
             bottom: 132.22499449062502
           }
         ]
       }}

  """
  @spec extract_words_from_binary(binary(), pages(), [word_option()]) :: result([word()])
  def extract_words_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name, password: password, font: font} =
      validate_opts!(opts, font: false)

    call(
      name,
      :extract_words_from_binary,
      [binary, pages, %{password: password, font: font}],
      timeout
    )
  end

  @doc """
  Extracts tables from PDF pages together with their position on the page.

  Each page maps to the list of tables found on it. A table is a map with its `:rows`, each one a
  list of cells read left to right, and the edges of its bounding box, `:left`, `:right`, `:top` and
  `:bottom`, in PDF points measured from the top left corner of the page. A cell is `nil` when the
  table has a cell there but no text could be assigned to it. The bounding box can be used as an area
  with the other functions, for example to read the text right below a table.

  See `extract_text/3` for details on how to specify pages, areas, and options.

  ## Options

  Besides `:timeout`, `:name` and `:password`, this function accepts how the edges of the tables
  are found:

  - `:vertical_strategy` - how to find the columns (default: `:lines`)
  - `:horizontal_strategy` - how to find the rows (default: `:lines`)

  Each strategy is one of:

  - `:lines` - use the lines drawn on the page, including the sides of rectangles, as cell borders
  - `:lines_strict` - like `:lines` but ignore the sides of rectangles
  - `:text` - infer the borders from the alignment of the words, for tables drawn without lines

  ## Examples

    Extract the tables of every page.

      iex> PdfExtractor.extract_tables("priv/fixtures/fatura.pdf")
      {:ok,
       %{
         0 => [
           %{
             rows: [["Item", "Quantidade", "Avaliar", "Quantia"]],
             left: 29.25,
             top: 190.5,
             right: 582.75,
             bottom: 211.5
           }
         ],
         1 => []
       }}

    Extract only the tables inside an area.

      iex> PdfExtractor.extract_tables("priv/fixtures/fatura.pdf", %{0 => {0, 180, 595, 260}})
      {:ok,
       %{
         0 => [
           %{
             rows: [["Item", "Quantidade", "Avaliar", "Quantia"]],
             left: 29.25,
             top: 190.5,
             right: 582.75,
             bottom: 211.5
           }
         ]
       }}

    Find the columns from the alignment of the words instead of the drawn lines.

      iex> PdfExtractor.extract_tables("priv/fixtures/fatura.pdf", 0,
      ...>   vertical_strategy: :text,
      ...>   horizontal_strategy: :lines
      ...> )
      {:ok,
       %{
         0 => [
           %{
             rows: [
               [nil, nil, "devedor:", "", "1 52", "5,59 €"],
               [nil, nil, "", "", "", ""],
               ["I", "tem Quantidad", "e", "Avaliar", "", "Quantia"]
             ],
             left: 44.25,
             top: 126.75,
             right: 568.0695,
             bottom: 211.5
           }
         ]
       }}

  """
  @spec extract_tables(file_path :: String.t(), pages(), [table_option()]) :: result([table()])
  def extract_tables(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts, @table_defaults)
    options = Map.take(opts, [:vertical_strategy, :horizontal_strategy, :password])
    call(name, :extract_tables, [file_path, pages, options], timeout)
  end

  @doc """
  Extracts tables from PDF binary data. See `extract_tables/3` for the shape of each table and its
  options, and `extract_text/3` for details on how to specify pages and areas.

  ## Examples

      iex> content = File.read!("priv/fixtures/fatura.pdf")
      ...> PdfExtractor.extract_tables_from_binary(content, 0)
      {:ok,
       %{
         0 => [
           %{
             rows: [["Item", "Quantidade", "Avaliar", "Quantia"]],
             left: 29.25,
             top: 190.5,
             right: 582.75,
             bottom: 211.5
           }
         ]
       }}

  """
  @spec extract_tables_from_binary(binary(), pages(), [table_option()]) :: result([table()])
  def extract_tables_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts, @table_defaults)
    options = Map.take(opts, [:vertical_strategy, :horizontal_strategy, :password])
    call(name, :extract_tables_from_binary, [binary, pages, options], timeout)
  end

  @doc """
  Extracts the size, edges and rotation of PDF pages.

  Each page maps to its `:width` and `:height` in PDF points, its `:rotation` in degrees, one of
  `0`, `90`, `180` or `270`, and the `:left`, `:top`, `:right` and `:bottom` edges of the page.

  The edges are the frame used by the areas and positions of the other functions, so read them before
  choosing a bounding box. The top left corner is `0, 0` on most pages, but not on all: a page can
  start at other coordinates, even negative ones. The area of a whole page is
  `{left, top, right, bottom}`.

  When all pages are requested, the size of the map is the number of pages of the document.

  Pages are an integer or a list of page numbers as in `extract_text/3`. Areas do not apply here.
  Accepts the `:timeout`, `:name` and `:password` options.

  ## Examples

    Get the size of every page.

      iex> PdfExtractor.extract_page_info("priv/fixtures/fatura.pdf")
      {:ok,
       %{
         0 => %{
           width: 612.0,
           height: 792.0,
           rotation: 0,
           left: 0.0,
           top: 0.0,
           right: 612.0,
           bottom: 792.0
         },
         1 => %{
           width: 595.2756,
           height: 841.8898,
           rotation: 0,
           left: 0.0,
           top: 0.0,
           right: 595.2756,
           bottom: 841.8898
         }
       }}

    Count the pages of a document.

      iex> {:ok, pages} =
      ...>   PdfExtractor.extract_page_info("priv/fixtures/frankenstein-mary-shelley.pdf")
      ...>
      ...> map_size(pages)
      17

  """
  @spec extract_page_info(file_path :: String.t(), page() | [page()], [option()]) ::
          {:ok, %{optional(page()) => page_info()}} | {:error, Exception.t()}
  def extract_page_info(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name, password: password} = validate_opts!(opts)
    call(name, :extract_page_info, [file_path, pages, %{password: password}], timeout)
  end

  @doc """
  Extracts the size, edges and rotation of pages from PDF binary data. See `extract_page_info/3` for details.

  ## Examples

      iex> content = File.read!("priv/fixtures/fatura.pdf")
      ...> PdfExtractor.extract_page_info_from_binary(content, 1)
      {:ok,
       %{
         1 => %{
           width: 595.2756,
           height: 841.8898,
           rotation: 0,
           left: 0.0,
           top: 0.0,
           right: 595.2756,
           bottom: 841.8898
         }
       }}

  """
  @spec extract_page_info_from_binary(binary(), page() | [page()], [option()]) ::
          {:ok, %{optional(page()) => page_info()}} | {:error, Exception.t()}
  def extract_page_info_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name, password: password} = validate_opts!(opts)

    call(name, :extract_page_info_from_binary, [binary, pages, %{password: password}], timeout)
  end

  @doc """
  Renders PDF pages to PNG images.

  Each page maps to the PNG binary of the page, or of the area when one is given, so the same
  function makes thumbnails of whole pages and crops of a single table or paragraph. Images are
  quantized to 256 colors, which keeps them small.

  Renders run one at a time across all servers, because PDFium, the library that draws the images,
  is not thread-safe. The time a call waits for its turn counts towards its `:timeout`.

  See `extract_text/3` for details on how to specify pages and areas.

  ## Options

  Besides `:timeout`, `:name` and `:password`, this function accepts:

  - `:width` - the width of the image in pixels. The height follows the proportions of the page
  - `:resolution` - pixels per inch (default: `72`, which gives one pixel per point)
  - `:antialias` - when `true`, smooths the edges of text and lines (default: `false`)

  `:width` and `:resolution` cannot be given together.

  Returns an error when the image of the full page, before an area is cut out of it, has more pixels
  than the `:max_pixels` limit in the application config (default: 50 million).

  ## Examples

    Render a thumbnail of the first page.

      iex> {:ok, %{0 => png}} = PdfExtractor.render_pages("priv/fixtures/fatura.pdf", 0, width: 200)
      ...> <<_::binary-size(16), width::32, height::32, _::binary>> = png
      ...> {width, height}
      {200, 259}

    Render only the area of a table.

      iex> {:ok, %{0 => png}} =
      ...>   PdfExtractor.render_pages("priv/fixtures/fatura.pdf", %{0 => {0, 180, 595, 260}},
      ...>     width: 200
      ...>   )
      ...>
      ...> <<_::binary-size(16), width::32, height::32, _::binary>> = png
      ...> {width, height}
      {200, 26}

  """
  @spec render_pages(file_path :: String.t(), pages(), [render_option()]) :: result(binary())
  def render_pages(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_render_opts!(opts)
    options = Map.take(opts, [:width, :resolution, :antialias, :password])
    call(name, :render_pages, [file_path, pages, options], timeout)
  end

  @doc """
  Renders pages from PDF binary data to PNG images. See `render_pages/3` for its options and
  `extract_text/3` for details on how to specify pages and areas.

  ## Examples

      iex> content = File.read!("priv/fixtures/fatura.pdf")
      ...> {:ok, %{0 => png}} = PdfExtractor.render_pages_from_binary(content, 0, width: 200)
      ...> <<_::binary-size(16), width::32, height::32, _::binary>> = png
      ...> {width, height}
      {200, 259}

  """
  @spec render_pages_from_binary(binary(), pages(), [render_option()]) :: result(binary())
  def render_pages_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_render_opts!(opts)
    options = Map.take(opts, [:width, :resolution, :antialias, :password])
    call(name, :render_pages_from_binary, [binary, pages, options], timeout)
  end

  @doc """
  Extracts metadata from a PDF file info trailers. Typically includes "CreationDate", "ModDate", "Producer", et cetera.

  ## Examples

      iex> PdfExtractor.extract_metadata("priv/fixtures/frankenstein-mary-shelley.pdf")
      {:ok, %{"CreationDate" => "D:20260403141150", "Creator" => "PDFium", "Producer" => "PDFium"}}

  """
  @spec extract_metadata(file_path :: String.t(), [option()]) ::
          {:ok, %{optional(String.t()) => term()}} | {:error, Exception.t()}
  def extract_metadata(file_path, opts \\ []) do
    %{timeout: timeout, name: name, password: password} = validate_opts!(opts)
    call(name, :extract_metadata, [file_path, %{password: password}], timeout)
  end

  @doc """
  Extracts metadata from PDF binary data. Similar to `extract_metadata/1` but works with PDF data in memory instead of
  files.

  ## Examples

      iex> content = File.read!("priv/fixtures/frankenstein-mary-shelley.pdf")
      ...> PdfExtractor.extract_metadata_from_binary(content)
      {:ok, %{"CreationDate" => "D:20260403141150", "Creator" => "PDFium", "Producer" => "PDFium"}}

  """
  @spec extract_metadata_from_binary(binary(), [option()]) ::
          {:ok, %{optional(String.t()) => term()}} | {:error, Exception.t()}
  def extract_metadata_from_binary(binary, opts \\ []) do
    %{timeout: timeout, name: name, password: password} = validate_opts!(opts)

    call(name, :extract_metadata_from_binary, [binary, %{password: password}], timeout)
  end

  # The deadline lets the server skip requests whose caller already gave up.
  defp call(name, function, args, timeout) do
    GenServer.call(name, {function, args, deadline(timeout)}, timeout)
  end

  defp deadline(:infinity), do: :infinity
  defp deadline(timeout), do: System.monotonic_time(:millisecond) + timeout

  # The errors name only the keys: a value can be the password, even under a misspelled key. The
  # password travels inside a function, so exit reasons and crash logs do not print it.
  defp validate_opts!(opts, extra_defaults \\ []) do
    defaults = [timeout: @default_timeout, name: __MODULE__, password: nil] ++ extra_defaults

    if not Keyword.keyword?(opts) do
      raise ArgumentError, "expected the options to be a keyword list"
    end

    case Keyword.validate(opts, defaults) do
      {:ok, opts} ->
        Enum.each(opts, &validate_opt!/1)
        password = opts[:password]
        %{Map.new(opts) | password: fn -> password end}

      {:error, keys} ->
        allowed = Keyword.keys(defaults)
        kind = if keys -- allowed == [], do: "duplicate", else: "unknown"

        raise ArgumentError,
              "#{kind} keys #{inspect(keys)}, the allowed keys are: #{inspect(allowed)}"
    end
  end

  defp validate_opt!({:password, password}) when is_binary(password) or is_nil(password), do: :ok

  defp validate_opt!({:password, _password}) do
    raise ArgumentError, "expected :password to be a string or nil"
  end

  defp validate_opt!({:font, font}) when is_boolean(font), do: :ok

  defp validate_opt!({:font, font}) do
    raise ArgumentError, "expected :font to be a boolean, got: #{inspect(font)}"
  end

  defp validate_opt!({:layout, layout}) when is_boolean(layout), do: :ok

  defp validate_opt!({:layout, layout}) do
    raise ArgumentError, "expected :layout to be a boolean, got: #{inspect(layout)}"
  end

  defp validate_opt!({key, strategy})
       when key in [:vertical_strategy, :horizontal_strategy] and strategy in @table_strategies, do: :ok

  defp validate_opt!({key, strategy}) when key in [:vertical_strategy, :horizontal_strategy] do
    raise ArgumentError,
          "expected #{inspect(key)} to be one of #{inspect(@table_strategies)}, got: #{inspect(strategy)}"
  end

  defp validate_opt!({:width, width}) when is_nil(width) or (is_integer(width) and width > 0), do: :ok

  defp validate_opt!({:width, width}) do
    raise ArgumentError, "expected :width to be a positive integer, got: #{inspect(width)}"
  end

  defp validate_opt!({:resolution, resolution}) when is_nil(resolution) or (is_number(resolution) and resolution > 0),
    do: :ok

  defp validate_opt!({:resolution, resolution}) do
    raise ArgumentError,
          "expected :resolution to be a positive number, got: #{inspect(resolution)}"
  end

  defp validate_opt!({:antialias, antialias}) when is_boolean(antialias), do: :ok

  defp validate_opt!({:antialias, antialias}) do
    raise ArgumentError, "expected :antialias to be a boolean, got: #{inspect(antialias)}"
  end

  defp validate_opt!(_other), do: :ok

  defp validate_render_opts!(opts) do
    opts = validate_opts!(opts, @render_defaults)

    if opts.width && opts.resolution do
      raise ArgumentError, ":width and :resolution cannot be given together"
    end

    opts
  end

  # Server

  @doc false
  @impl true
  def init([] = state) do
    try do
      :ok = PdfExtractor.PdfPlumber.start()
    rescue
      e in RuntimeError ->
        if e.message =~ ~r/Python interpreter has already been initialized/ do
          :ok
        else
          reraise e, __STACKTRACE__
        end
    end

    {:ok, state}
  end

  @doc false
  @impl true
  # Nodes that run version 0.11.0 send no deadline and the password as it is.
  def handle_call({function, args}, from, state) when is_atom(function) and is_list(args) do
    handle_call({function, args, :infinity}, from, state)
  end

  def handle_call({function, args, deadline}, {caller, _tag}, state) when is_atom(function) and is_list(args) do
    if gave_up?(caller, deadline) do
      {:noreply, state}
    else
      args = List.update_at(args, -1, &unwrap_password/1)
      {:reply, {:ok, apply(PdfExtractor.PdfPlumber, function, args)}, state}
    end
  rescue
    exception -> {:reply, {:error, exception}, state}
  catch
    # Pythonx exits when its own process does not answer in time. That must not stop this server.
    :exit, reason ->
      message = "the call to Python exited: " <> Exception.format_exit(reason)
      {:reply, {:error, RuntimeError.exception(message)}, state}
  end

  defp unwrap_password(%{password: password} = options) when is_function(password, 0) do
    %{options | password: password.()}
  end

  defp unwrap_password(options), do: options

  # Each node has its own monotonic clock, so a deadline from another node means nothing here.
  defp gave_up?(caller, _deadline) when node(caller) != node(), do: false
  defp gave_up?(caller, deadline), do: expired?(deadline) or not Process.alive?(caller)

  defp expired?(:infinity), do: false
  defp expired?(deadline), do: System.monotonic_time(:millisecond) >= deadline
end
