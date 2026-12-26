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
  @repair_settings [:default, :prepress, :printer, :ebook, :screen]
  @unicode_forms [:nfc, :nfd, :nfkc, :nfkd]
  @area_modes [:within, :crop, :outside]
  # Every function takes the repair options. The ones that read characters take the reading
  # options, and the ones that take areas, but do not draw them, take the area options.
  @repair_defaults [repair: false, repair_setting: :default, gs_path: nil]
  @reading_defaults [unicode_norm: nil, dedupe_chars: false, dedupe_tolerance: nil]
  @area_defaults [area_mode: :within]
  # How pdfminer groups characters into lines and lines into boxes.
  @layout_analysis [
    line_overlap: :distance,
    char_margin: :distance,
    line_margin: :distance,
    word_margin: :distance,
    boxes_flow: :flow,
    detect_vertical: :boolean,
    all_texts: :boolean
  ]

  @directions [:ttb, :btt, :ltr, :rtl]
  # How pdfplumber groups characters into words, and the type of each setting. `nil` leaves the
  # default of pdfplumber in place.
  @word_settings [
    x_tolerance: :distance,
    y_tolerance: :distance,
    x_tolerance_ratio: :distance,
    y_tolerance_ratio: :distance,
    keep_blank_chars: :boolean,
    use_text_flow: :boolean,
    line_dir: {:one_of, @directions},
    char_dir: {:one_of, @directions},
    line_dir_rotated: {:one_of, @directions},
    char_dir_rotated: {:one_of, @directions},
    split_at_punctuation: :punctuation,
    expand_ligatures: :boolean
  ]
  # How pdfplumber lays words out as text.
  @layout_settings [
    x_density: :positive_number,
    y_density: :positive_number,
    x_shift: :number,
    y_shift: :number,
    line_dir_render: {:one_of, @directions},
    char_dir_render: {:one_of, @directions}
  ]
  # The size of the laid out text. A table sets it from each cell.
  @layout_sizes [
    layout_width: :distance,
    layout_height: :distance,
    layout_width_chars: :count,
    layout_height_chars: :count
  ]
  @word_keys Keyword.keys(@word_settings)
  @text_keys [:layout] ++ Keyword.keys(@word_settings ++ @layout_settings ++ @layout_sizes)
  @word_defaults Enum.map(@word_keys, &{&1, nil})
  @text_defaults [layout: false] ++ Enum.map(@text_keys -- [:layout], &{&1, nil})

  @table_strategies [:lines, :lines_strict, :text, :explicit]
  # The same settings for the text of tables, under a `text_` prefix. The first group also finds
  # the words of the `:text` strategy.
  @table_word_settings Enum.map(@word_settings, fn {key, type} -> {:"text_#{key}", type} end)
  @table_cell_settings Enum.map([layout: :boolean] ++ @layout_settings, fn {key, type} ->
                         {:"text_#{key}", type}
                       end)
  @table_lines [:explicit_vertical_lines, :explicit_horizontal_lines]
  @table_word_counts [:min_words_vertical, :min_words_horizontal]
  @table_tolerances [
    :snap_tolerance,
    :snap_x_tolerance,
    :snap_y_tolerance,
    :join_tolerance,
    :join_x_tolerance,
    :join_y_tolerance,
    :edge_min_length,
    :edge_min_length_prefilter,
    :intersection_tolerance,
    :intersection_x_tolerance,
    :intersection_y_tolerance
  ]
  # The settings of pdfplumber's table finder. `nil` leaves its default in place.
  @table_settings [:vertical_strategy, :horizontal_strategy] ++
                    @table_lines ++
                    @table_word_counts ++ @table_tolerances ++ Keyword.keys(@table_word_settings)
  @table_defaults [vertical_strategy: :lines, horizontal_strategy: :lines, cells: false] ++
                    Enum.map(
                      (@table_settings -- [:vertical_strategy, :horizontal_strategy]) ++
                        Keyword.keys(@table_cell_settings),
                      &{&1, nil}
                    )
  @render_defaults [width: nil, height: nil, resolution: nil, antialias: false]

  # What each option accepts. The server checks `:name` and `:timeout`.
  @option_types Map.new(
                  [
                    layout: :boolean,
                    strip: :boolean,
                    regex: :boolean,
                    case_sensitive: :boolean,
                    main_group: :count,
                    font: :boolean,
                    color: :boolean,
                    direction: :boolean,
                    cells: :boolean,
                    repair: :boolean,
                    repair_setting: {:one_of, @repair_settings},
                    gs_path: :string,
                    unicode_norm: {:one_of, @unicode_forms},
                    dedupe_chars: :boolean,
                    dedupe_tolerance: :distance,
                    area_mode: {:one_of, @area_modes},
                    strict: :boolean,
                    antialias: :boolean,
                    width: :positive_integer,
                    height: :positive_integer,
                    resolution: :positive_number,
                    vertical_strategy: {:one_of, @table_strategies},
                    horizontal_strategy: {:one_of, @table_strategies}
                  ] ++
                    @layout_analysis ++
                    @word_settings ++
                    @layout_settings ++
                    @layout_sizes ++
                    @table_word_settings ++
                    @table_cell_settings ++
                    Enum.map(@table_lines, &{&1, :numbers}) ++
                    Enum.map(@table_word_counts, &{&1, :count}) ++
                    Enum.map(@table_tolerances, &{&1, :distance})
                )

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
  A color as the numbers the PDF gives, each from `0.0` to `1.0`: one for gray, three for red, green
  and blue, or four for cyan, magenta, yellow and black. `nil` when the color is not a list of
  numbers, such as a pattern.
  """
  @type color :: [float()] | nil

  @typedoc """
  The direction that lines follow each other, or that characters follow each other in a line: top to
  bottom, bottom to top, left to right, or right to left.
  """
  @type direction :: :ttb | :btt | :ltr | :rtl

  @typedoc """
  A word and the edges of its bounding box in PDF points. The font keys are there only with
  `font: true`, the color keys only with `color: true`, and `:upright` and `:direction` only with
  `direction: true`.
  """
  @type word :: %{
          required(:text) => String.t(),
          required(:left) => float(),
          required(:right) => float(),
          required(:top) => float(),
          required(:bottom) => float(),
          optional(:font_name) => String.t(),
          optional(:font_size) => float(),
          optional(:fill_color) => color(),
          optional(:stroke_color) => color(),
          optional(:upright) => boolean(),
          optional(:direction) => direction()
        }

  @typedoc """
  A character: its text, the edges of its box in PDF points, its font and its colors. `:upright` is
  `false` for a character that is rotated. `:mcid` and `:tag` are the number and the name of the
  marked content that the character is in, when the PDF is tagged.
  """
  @type character :: %{
          text: String.t(),
          left: float(),
          right: float(),
          top: float(),
          bottom: float(),
          font_name: String.t(),
          font_size: float(),
          upright: boolean(),
          fill_color: color(),
          stroke_color: color(),
          mcid: non_neg_integer() | nil,
          tag: String.t() | nil
        }

  @typedoc """
  A block of text that the layout analysis found, such as a paragraph: its lines joined by line
  breaks, and the edges of the box around it in PDF points. `:vertical` is `true` for a block of
  text that runs down the page.
  """
  @type text_box :: %{
          text: String.t(),
          left: float(),
          right: float(),
          top: float(),
          bottom: float(),
          vertical: boolean()
        }

  @typedoc """
  An image on a page: the edges of the box it is drawn in, in PDF points, and what the PDF says
  about the picture it holds. `:pixel_width` and `:pixel_height` are the size of the picture,
  `:bits` the number of bits for each color part, and `:mask` is `true` for a stencil that only
  says where to paint.
  """
  @type image :: %{
          name: String.t() | nil,
          left: float(),
          right: float(),
          top: float(),
          bottom: float(),
          pixel_width: pos_integer() | nil,
          pixel_height: pos_integer() | nil,
          bits: pos_integer() | nil,
          color_space: String.t() | nil,
          mask: boolean(),
          mcid: non_neg_integer() | nil,
          tag: String.t() | nil
        }

  @typedoc """
  A line, rectangle or curve drawn on a page: the edges of the box around it in PDF points, how it
  is painted, and the points it goes through as `{x, y}`. A curve lists the points where each of its
  parts ends.
  """
  @type shape :: %{
          type: :line | :rect | :curve,
          left: float(),
          right: float(),
          top: float(),
          bottom: float(),
          line_width: float(),
          stroke: boolean(),
          fill: boolean(),
          stroke_color: color(),
          fill_color: color(),
          points: [{float(), float()}],
          mcid: non_neg_integer() | nil,
          tag: String.t() | nil
        }

  @typedoc """
  An element of the structure tree of a tagged PDF, such as a heading or a paragraph. `:type` is
  its tag, such as `"H1"` or `"P"`. `:mcids` are the numbers of the marked content it holds on the
  page, which characters, images and shapes carry as `:mcid`. `:children` are the elements inside
  it.
  """
  @type structure_element :: %{
          type: String.t() | nil,
          id: String.t() | nil,
          title: String.t() | nil,
          lang: String.t() | nil,
          alt_text: String.t() | nil,
          actual_text: String.t() | nil,
          mcids: [non_neg_integer()],
          children: [structure_element()]
        }

  @typedoc """
  A match of `search/4`: the text that matched and the edges of the box around it in PDF points.
  `:groups` has the text of each group of a regular expression, or `nil` for a group that matched
  nothing.
  """
  @type match :: %{
          text: String.t(),
          left: float(),
          right: float(),
          top: float(),
          bottom: float(),
          groups: [String.t() | nil]
        }

  @typedoc "A line of text and the edges of the box around it in PDF points."
  @type text_line :: %{
          text: String.t(),
          left: float(),
          right: float(),
          top: float(),
          bottom: float()
        }

  @typedoc """
  An annotation, such as a link, a note or a highlight, and the edges of its box in PDF points.
  `:subtype` is the kind of annotation as the PDF names it, such as `"Link"`. `:uri` is the address
  a link opens. `:title` is most often the author. Each of these is `nil` when the annotation does
  not have it.
  """
  @type annotation :: %{
          subtype: String.t() | nil,
          uri: String.t() | nil,
          title: String.t() | nil,
          contents: String.t() | nil,
          left: float(),
          right: float(),
          top: float(),
          bottom: float()
        }

  @typedoc """
  The edges of a box, `{left, top, right, bottom}`, in PDF points. It can be passed as an `t:area/0`.
  """
  @type box :: {float(), float(), float(), float()}

  @typedoc """
  A table: its rows of cells, and the edges of its bounding box in PDF points. The `:cells` key is
  there only with `cells: true`. It has the box of each cell, in the same order as `:rows`, and `nil`
  where the row has no cell.
  """
  @type table :: %{
          required(:rows) => [[String.t() | nil]],
          required(:left) => float(),
          required(:right) => float(),
          required(:top) => float(),
          required(:bottom) => float(),
          optional(:cells) => [[box() | nil]]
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
  @type table_strategy :: :lines | :lines_strict | :text | :explicit

  @typedoc """
  A distance or length in PDF points that tunes how `extract_tables/3` finds tables. Each takes a
  number of zero or more, or `nil` for the default.
  """
  @type table_tolerance ::
          :snap_tolerance
          | :snap_x_tolerance
          | :snap_y_tolerance
          | :join_tolerance
          | :join_x_tolerance
          | :join_y_tolerance
          | :edge_min_length
          | :edge_min_length_prefilter
          | :intersection_tolerance
          | :intersection_x_tolerance
          | :intersection_y_tolerance

  @typedoc "An option of `start_link/1`."
  @type start_option :: {:name, GenServer.name()}

  @typedoc "An option that every extraction function accepts."
  @type option ::
          {:timeout, timeout()}
          | {:name, GenServer.server()}
          | {:password, String.t() | nil}
          | {:repair, boolean()}
          | {:repair_setting, :default | :prepress | :printer | :ebook | :screen}
          | {:gs_path, String.t() | nil}

  @typedoc """
  An option of the functions that read characters. See the reading options of `extract_text/3`.
  """
  @type reading_option ::
          {:unicode_norm, :nfc | :nfd | :nfkc | :nfkd | nil}
          | {:dedupe_chars, boolean()}
          | {:dedupe_tolerance, number() | nil}

  @typedoc "How an area picks its content. See the area modes of `extract_text/3`."
  @type area_option :: {:area_mode, :within | :crop | :outside}

  @typedoc "An option of `extract_text_boxes/3` and `extract_text_boxes_from_binary/3`."
  @type text_box_option ::
          option()
          | area_option()
          | {:unicode_norm, :nfc | :nfd | :nfkc | :nfkd | nil}
          | {:line_overlap, number() | nil}
          | {:char_margin, number() | nil}
          | {:line_margin, number() | nil}
          | {:word_margin, number() | nil}
          | {:boxes_flow, number() | false | nil}
          | {:detect_vertical, boolean() | nil}
          | {:all_texts, boolean() | nil}

  @typedoc """
  An option that changes how characters are grouped into words. `nil` keeps the default. See the
  word options of `extract_text/3`.
  """
  @type word_grouping_option ::
          {:x_tolerance, number() | nil}
          | {:y_tolerance, number() | nil}
          | {:x_tolerance_ratio, number() | nil}
          | {:y_tolerance_ratio, number() | nil}
          | {:keep_blank_chars, boolean() | nil}
          | {:use_text_flow, boolean() | nil}
          | {:line_dir, direction() | nil}
          | {:char_dir, direction() | nil}
          | {:line_dir_rotated, direction() | nil}
          | {:char_dir_rotated, direction() | nil}
          | {:split_at_punctuation, boolean() | String.t() | nil}
          | {:expand_ligatures, boolean() | nil}

  @typedoc """
  An option that changes how words are laid out as text. `nil` keeps the default. See the layout
  options of `extract_text/3`.
  """
  @type text_layout_option ::
          {:layout, boolean()}
          | {:x_density, number() | nil}
          | {:y_density, number() | nil}
          | {:x_shift, number() | nil}
          | {:y_shift, number() | nil}
          | {:layout_width, number() | nil}
          | {:layout_height, number() | nil}
          | {:layout_width_chars, non_neg_integer() | nil}
          | {:layout_height_chars, non_neg_integer() | nil}
          | {:line_dir_render, direction() | nil}
          | {:char_dir_render, direction() | nil}

  @typedoc "An option of `extract_text/3` and `extract_text_from_binary/3`."
  @type text_option ::
          option()
          | reading_option()
          | area_option()
          | word_grouping_option()
          | text_layout_option()

  @typedoc "An option of `search/4` and `search_from_binary/4`."
  @type search_option ::
          option()
          | {:regex, boolean()}
          | {:case_sensitive, boolean()}
          | {:main_group, non_neg_integer()}
          | reading_option()
          | area_option()
          | word_grouping_option()
          | text_layout_option()

  @typedoc "An option of `extract_text_lines/3` and `extract_text_lines_from_binary/3`."
  @type text_line_option ::
          option()
          | {:strip, boolean()}
          | reading_option()
          | area_option()
          | word_grouping_option()
          | text_layout_option()

  @typedoc "An option of `extract_words/3` and `extract_words_from_binary/3`."
  @type word_option ::
          option()
          | {:font, boolean()}
          | {:color, boolean()}
          | {:direction, boolean()}
          | reading_option()
          | area_option()
          | word_grouping_option()

  @typedoc """
  An option for the text of tables: a word or layout option of `extract_text/3` under a `text_`
  prefix. `nil` keeps the default.
  """
  @type table_text_option ::
          {:text_x_tolerance, number() | nil}
          | {:text_y_tolerance, number() | nil}
          | {:text_x_tolerance_ratio, number() | nil}
          | {:text_y_tolerance_ratio, number() | nil}
          | {:text_keep_blank_chars, boolean() | nil}
          | {:text_use_text_flow, boolean() | nil}
          | {:text_line_dir, direction() | nil}
          | {:text_char_dir, direction() | nil}
          | {:text_line_dir_rotated, direction() | nil}
          | {:text_char_dir_rotated, direction() | nil}
          | {:text_split_at_punctuation, boolean() | String.t() | nil}
          | {:text_expand_ligatures, boolean() | nil}
          | {:text_layout, boolean() | nil}
          | {:text_x_density, number() | nil}
          | {:text_y_density, number() | nil}
          | {:text_x_shift, number() | nil}
          | {:text_y_shift, number() | nil}
          | {:text_line_dir_render, direction() | nil}
          | {:text_char_dir_render, direction() | nil}

  @typedoc "An option of `extract_tables/3` and `extract_tables_from_binary/3`."
  @type table_option ::
          option()
          | {:vertical_strategy, table_strategy()}
          | {:horizontal_strategy, table_strategy()}
          | {:explicit_vertical_lines, [number()] | nil}
          | {:explicit_horizontal_lines, [number()] | nil}
          | {:min_words_vertical, non_neg_integer() | nil}
          | {:min_words_horizontal, non_neg_integer() | nil}
          | {table_tolerance(), number() | nil}
          | table_text_option()
          | reading_option()
          | area_option()
          | {:cells, boolean()}

  @typedoc "An option of `render_pages/3` and `render_pages_from_binary/3`."
  @type render_option ::
          option()
          | {:width, pos_integer() | nil}
          | {:height, pos_integer() | nil}
          | {:resolution, number() | nil}
          | {:antialias, boolean()}

  @typedoc """
  The result of an extraction: a map from each page to its value, or an error. When a page was given
  a list of areas, its value is a list with one item for each area.
  """
  @type result(value) :: {:ok, %{optional(page()) => value | [value]}} | {:error, Exception.t()}

  # Client

  @doc """
  Starts a PDF server linked to the caller and returns `{:ok, pid}`.

  Add `PdfExtractor` to your supervision tree or call this function in IEx.
  The server registers as `PdfExtractor` by default. To use a different name,
  pass `:name` here and when you call the server.

  To run a second server under the same supervisor, give it a unique name.
  The name is also its child ID. Add this child alongside `PdfExtractor`.

      {PdfExtractor, name: :invoices}

  Returns `{:error, {:already_started, pid}}` if the name is in use.
  Unknown options raise `ArgumentError`.

  If Python setup fails, for example because the server cannot create its
  cache directory, the server exits. A caller that traps exits, such as a
  supervisor, receives `{:error, reason}`. Otherwise, the caller exits too.

  ## Examples

      iex> {:ok, pid} = PdfExtractor.start_link(name: :invoices)
      ...> Process.whereis(:invoices) == pid
      true
      iex> GenServer.stop(pid)
      :ok

  """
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
  Reads text from a PDF file and returns `{:ok, by_page}`.

  Each page number maps to a string. A page or area with no text gives `""`
  with the default options. A list of areas gives a list of strings.

      iex> areas = %{0 => [{0, 0, 68, 40}, {68, 0, 130, 40}]}
      ...> PdfExtractor.extract_text("priv/fixtures/fatura.pdf", areas)
      {:ok, %{0 => ["Text", "Example Bill"]}}

  ## Pages and areas

  Page numbers start at `0`. Pass an integer for one page or a list such as
  `[0, 1]` for several. Omit `pages` or pass `[]` for all pages. The result
  skips out-of-range numbers and keeps the original page numbers. If none
  are in range, the result is `{:ok, %{}}`.

  To select areas, pass a map keyed by page number. You can mix these
  values in the same map.

  - `nil` selects the whole page.
  - A box such as `{0, 0, 300, 200}` selects one area.
  - A list of boxes gives one result per box, in order, even for a single
    box. An empty list gives `[]` for that page.

  A box is `{left, top, right, bottom}` in PDF points. Measure right and
  down from the top left of the page. Use `extract_page_info/3` to check the
  page bounds. The box must have positive width and height. It can cross
  the edge of the page, but a box fully outside the page gives an error.
  Text extraction keeps only characters that fit fully inside the box.

  An empty map selects no pages and gives `{:ok, %{}}`. The page info
  functions take page numbers only. The metadata functions read the whole
  document.

  ## Shared options

  All extraction and rendering functions accept these options. For functions
  with a `pages` argument, pass `[]` before the options to select all pages.

  - `:name` selects the server by name or PID. It defaults to `PdfExtractor`.
  - `:timeout` sets how long to wait for a reply in milliseconds. It defaults
    to `5_000`. Use `:infinity` to wait without a limit. The wait includes
    time in the queue behind other requests. The server skips a request
    that is still queued when its time runs out, unless it comes from
    another node. It finishes a request that has already started.
  - `:password` takes the password as a string. It defaults to `nil`.

  ## Repair options

  All functions take these options too.

  - `:repair` runs the PDF through [Ghostscript](https://www.ghostscript.com)
    first when `true`, and reads the copy that it writes. This can fix a
    file that is damaged or that pdfplumber cannot read. It defaults to
    `false`.
  - `:repair_setting` picks the Ghostscript preset that writes the copy:
    `:default`, `:prepress`, `:printer`, `:ebook` or `:screen`. The last
    two shrink images. It defaults to `:default`.
  - `:gs_path` is the path of the Ghostscript program. It defaults to
    the `gs` on the `PATH` of the server.

  A repair needs Ghostscript on the machine. Without it, the call returns
  `{:error, %Pythonx.Error{}}`. It is slow, because Ghostscript reads and
  writes the whole document for each call. Ghostscript runs as its own
  program, so the `:max_stream_bytes` limit does not cover what it reads.
  It gets the `:password` on its command line, where other users of the
  machine may see it.

  ## Reading options

  The functions that read characters take these options: the text, word,
  search, text line, character and table functions.

  - `:unicode_norm` rewrites each character in a Unicode normal form:
    `:nfc`, `:nfd`, `:nfkc` or `:nfkd`. The last two also turn
    look-alike characters into plain ones, such as `ﬁ` into `fi` and `¼`
    into `1⁄4`. It defaults to `nil`, which keeps the characters of the
    PDF.
  - `:dedupe_chars` drops a character that is drawn again on top of
    itself when `true`. Some PDFs do this to make text look bold, which
    gives text such as `"BBoolldd"`. It defaults to `false`.
  - `:dedupe_tolerance` is how far apart, in PDF points, two such
    characters can be. It defaults to `1` and only matters with
    `dedupe_chars: true`.

  ## Area modes

  The functions that take areas, apart from `render_pages/3`, take
  `:area_mode`. It sets what an area picks.

  - `:within`, the default, keeps what fits fully inside the area.
  - `:crop` also keeps what the edge of the area cuts through, and cuts
    its box to the area. A word that is half inside gives the characters
    that touch the area.
  - `:outside` keeps what lies fully outside the area. Use it to read a
    page without one part, such as a stamp or a side note. What the edge
    of the area cuts through is left out, so a word on the edge keeps
    only the characters that are clear of it.

  ## Word options

  `extract_text/3`, `extract_words/3`, `search/4` and `extract_text_lines/3`
  group characters into words in the same way. These options change how.
  Leave an option out or pass `nil` to keep its default.

  - `:x_tolerance` is the widest gap between two characters of one word,
    in PDF points. It defaults to `3`.
  - `:y_tolerance` is how far apart the tops of two characters of one
    line can be, in PDF points. It defaults to `3`.
  - `:x_tolerance_ratio` and `:y_tolerance_ratio` set the same limits as
    a share of the font size, such as `0.15`, so that they follow the
    size of the text. Each one replaces its tolerance in points.
  - `:keep_blank_chars` keeps the spaces that the PDF draws inside the
    words around them when `true`. It defaults to `false`: a space ends
    a word.
  - `:split_at_punctuation` makes a word of each punctuation mark. Pass
    `true` for the marks of ASCII, or a string with the marks to split
    at. It defaults to `false`.
  - `:expand_ligatures` turns a ligature such as `ﬁ` into its letters
    when `true`, the default.
  - `:use_text_flow` reads the characters in the order the PDF draws
    them when `true`, and does not sort them by position. It defaults to
    `false`.
  - `:line_dir` is the direction in which lines follow each other, and
    `:char_dir` the direction of the characters in a line. Each takes
    `:ttb` (top to bottom), `:btt`, `:ltr` (left to right) or `:rtl`.
    They default to `:ttb` and `:ltr`.
  - `:line_dir_rotated` and `:char_dir_rotated` do the same for text
    that is not upright, such as a label that runs up the side of a
    page. They default to the other two swapped: lines from left to
    right, characters from top to bottom.

  One direction of each pair must be vertical and the other horizontal.
  If not, the call returns `{:error, %Pythonx.Error{}}`.

  ## Layout options

  `extract_text/3`, `search/4` and `extract_text_lines/3` take these
  options. Leave an option out or pass `nil` to keep its default.

  - `:layout` adds spaces and blank lines that help keep columns aligned
    when `true`. It defaults to `false`.
  - `:x_density` is the number of PDF points that make one character,
    and `:y_density` the number that make one line. They default to
    `7.25` and `13`. A smaller number spreads the text out more.
  - `:x_shift` and `:y_shift` move the corner that the layout measures
    from, in PDF points. They default to `0`.
  - `:layout_width` and `:layout_height` set the size that the text
    fills with spaces and blank lines, in PDF points. They default to
    the size of the page or area. `:layout_width_chars` and
    `:layout_height_chars` set the same in characters and lines. Passing
    both forms for one side raises `ArgumentError`.
  - `:line_dir_render` and `:char_dir_render` set the order in which
    lines and characters are written to the string. They default to
    `:line_dir` and `:char_dir`.

  All but the last two only apply with `layout: true`.

  ## Shared errors

  The server returns `{:error, exception}` if it cannot read the PDF or
  process the selection. A missing file, a wrong or missing password on a
  protected file, a box fully outside the page, or a PDF over a memory
  limit gives `{:error, %Pythonx.Error{}}`.
  An argument such as `"0"` for `pages` gives `{:error, %FunctionClauseError{}}`.

  Unknown or duplicate option keys, invalid password types and options
  with a value of the wrong type or out of range raise `ArgumentError`
  before the call. If the server is down or the call times out, the
  caller exits.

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

    Split words at punctuation marks.

      iex> PdfExtractor.extract_text("priv/fixtures/fatura.pdf", %{0 => {0, 220, 595, 235}},
      ...>   split_at_punctuation: true
      ...> )
      {:ok, %{0 => "Trabalho 1 1 500 , 00 € 1 500 , 00 €"}}

  """
  @spec extract_text(file_path :: String.t(), pages(), [text_option()]) :: result(String.t())
  def extract_text(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_text_opts!(opts)
    call(name, :extract_text, [file_path, pages, text_options(opts)], timeout)
  end

  @doc ~S"""
  Reads text from PDF bytes in memory and returns `{:ok, by_page}`.

  Each page number maps to a string or, for a list of areas, a list of
  strings. Returns `{:error, exception}` if the server cannot read the
  binary or process the selection.

  See `extract_text/3` for pages, areas, word and layout options, shared
  options and errors.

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
    %{timeout: timeout, name: name} = opts = validate_text_opts!(opts)
    call(name, :extract_text_from_binary, [binary, pages, text_options(opts)], timeout)
  end

  @doc ~S"""
  Finds text in a PDF file and returns `{:ok, by_page}`.

  Each page number maps to a list of matches, in reading order. A list of
  areas gives one list per area. A page or area with no match gives `[]`.

  Each match is a map with the `:text` that matched and the edges of the
  box around it in PDF points (`:left`, `:top`, `:right` and `:bottom`).
  Pass the box as an area to render the match or to read what is near it.

  The search runs on the text that `extract_text/3` returns, line by line,
  with one space between words. A match cannot span two lines. Empty
  matches and matches of only spaces are left out.

  ## Patterns

  The pattern is a string. By default it is plain text, so `"(0%)"` finds
  exactly those characters.

  - `:regex` reads the pattern as a regular expression when `true`. It
    defaults to `false`. The syntax is the one of Python's
    [`re`](https://docs.python.org/3/library/re.html) module, which is
    close to the one of `Regex` but not the same. A named group, for
    example, is `(?P<name>...)`. `^` and `$` match the start and the end
    of the whole text. Start the pattern with `(?m)` to match them at
    each line.
  - `:case_sensitive` ignores the case of letters when `false`. It defaults
    to `true`.
  - `:main_group` picks the group whose text and box each match gets. It
    takes an integer of zero or more and defaults to `0`, the whole match.
    Use it to find a label and get only the value after it.

  With `regex: true`, each match also has the text of every group in
  `:groups`, in order. A group that took no part in the match gives `nil`.
  Without groups, `:groups` is `[]`.

  A pattern that is not a string, or an invalid option, raises
  `ArgumentError`. A pattern that is not a valid regular expression, or a
  `:main_group` the pattern does not have, gives
  `{:error, %Pythonx.Error{}}`. A slow regular expression keeps the server
  busy until it ends, even after the call times out.

  The word and layout options of `extract_text/3` change the text that the
  search runs on. With `layout: true`, for example, a match can have many
  spaces between words.

  See `extract_text/3` for pages, areas, shared options and errors.

  ## Examples

    Find a word on a page.

      iex> PdfExtractor.search("priv/fixtures/fatura.pdf", "Quantia", 0)
      {:ok,
       %{
         0 => [
           %{
             text: "Quantia",
             left: 534.0,
             top: 196.14225,
             right: 568.0695,
             bottom: 205.89225,
             groups: []
           }
         ]
       }}

    Find a label and get the value after it.

      iex> {:ok, %{0 => [total]}} =
      ...>   PdfExtractor.search("priv/fixtures/fatura.pdf", "(?m)^Total: (.+)$", 0,
      ...>     regex: true,
      ...>     main_group: 1
      ...>   )
      ...>
      ...> total.text
      "1 525,59 €"

    Count the matches on every page, ignoring case.

      iex> {:ok, pages} =
      ...>   PdfExtractor.search("priv/fixtures/fatura.pdf", "total", [], case_sensitive: false)
      ...>
      ...> Map.new(pages, fn {page, matches} -> {page, length(matches)} end)
      %{0 => 2, 1 => 0}

  """
  @spec search(file_path :: String.t(), pattern :: String.t(), pages(), [search_option()]) ::
          result([match()])
  def search(file_path, pattern, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_search_opts!(pattern, opts)
    call(name, :search, [file_path, pages, search_options(pattern, opts)], timeout)
  end

  @doc """
  Finds text in PDF bytes in memory.

  Returns `{:ok, by_page}` with a list of matches per page or one list per
  area. Returns `{:error, exception}` if the server cannot read the binary
  or run the search.

  See `search/4` for the matches, patterns and options, and `extract_text/3`
  for pages, areas, shared options and errors.

  ## Examples

      iex> content = File.read!("priv/fixtures/fatura.pdf")
      ...> {:ok, %{0 => [match]}} = PdfExtractor.search_from_binary(content, "FATURA", 0)
      ...> {match.left, match.top}
      {464.25, 27.770250000000033}

  """
  @spec search_from_binary(binary(), pattern :: String.t(), pages(), [search_option()]) ::
          result([match()])
  def search_from_binary(binary, pattern, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_search_opts!(pattern, opts)
    call(name, :search_from_binary, [binary, pages, search_options(pattern, opts)], timeout)
  end

  @doc """
  Reads lines of text and their positions from a PDF file and returns `{:ok, by_page}`.

  Each page number maps to a list of lines from top to bottom. A list of
  areas gives one list per area. A page or area with no text gives `[]`.

  Each line is a map with its `:text` and the edges of the box around it
  in PDF points (`:left`, `:top`, `:right` and `:bottom`). The lines are
  the same as in the string that `extract_text/3` returns.

  ## Line options

  - `:layout` adds spaces that keep columns aligned when `true`, as in
    `extract_text/3`. It defaults to `false`.
  - `:strip` removes the spaces at the start and end of each line when
    `true`. It defaults to `true` and only matters with `layout: true`.

  The other word and layout options of `extract_text/3` work here too.

  Returns `{:error, exception}` if the server cannot read the file or
  process the selection. A non-boolean `:layout` or `:strip` raises
  `ArgumentError`. See `extract_text/3` for pages, areas, shared options
  and errors.

  ## Examples

    Read the lines of an area.

      iex> PdfExtractor.extract_text_lines("priv/fixtures/fatura.pdf", %{0 => {0, 215, 612, 235}})
      {:ok,
       %{
         0 => [
           %{
             text: "Trabalho 1 1 500,00 € 1 500,00 €",
             left: 44.25,
             top: 221.64225,
             right: 567.98746875,
             bottom: 231.39225
           }
         ]
       }}

    Find the line that sits lowest on a page.

      iex> {:ok, %{0 => lines}} = PdfExtractor.extract_text_lines("priv/fixtures/fatura.pdf", 0)
      ...> Enum.max_by(lines, & &1.bottom).text
      "Total: 1 525,59 €"

  """
  @spec extract_text_lines(file_path :: String.t(), pages(), [text_line_option()]) ::
          result([text_line()])
  def extract_text_lines(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_text_opts!(opts, strip: true)
    options = Map.put(text_options(opts), :strip, opts.strip)
    call(name, :extract_text_lines, [file_path, pages, options], timeout)
  end

  @doc """
  Reads lines of text and their positions from PDF bytes in memory.

  Returns `{:ok, by_page}` with a list of line maps per page or one list
  per area. Returns `{:error, exception}` if the server cannot read the
  binary or process the selection.

  See `extract_text_lines/3` for the line fields and options, and
  `extract_text/3` for pages, areas, shared options and errors.

  ## Examples

      iex> content = File.read!("priv/fixtures/fatura.pdf")
      ...> {:ok, %{0 => lines}} = PdfExtractor.extract_text_lines_from_binary(content, 0)
      ...> lines |> Enum.take(2) |> Enum.map(& &1.text)
      ["Text Example Bill FATURA", "# 2025010002"]

  """
  @spec extract_text_lines_from_binary(binary(), pages(), [text_line_option()]) ::
          result([text_line()])
  def extract_text_lines_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_text_opts!(opts, strip: true)
    options = Map.put(text_options(opts), :strip, opts.strip)
    call(name, :extract_text_lines_from_binary, [binary, pages, options], timeout)
  end

  @doc """
  Reads words and their positions from a PDF file and returns `{:ok, by_page}`.

  Each page number maps to a list of words in the order `pdfplumber` reads
  them. A list of areas gives one word list per area. An area with no words
  gives `[]`.

  Each word is a map with its `:text` and the edges of its box in PDF points
  (`:left`, `:top`, `:right` and `:bottom`). Positions stay relative to the
  page even when you select an area.

  ## More about each word

  Each of these options adds keys to the words when `true`. They default
  to `false`, and any other value raises `ArgumentError`.

  - `:font` adds `:font_name` and `:font_size` (in points). It splits
    words where the font name or size changes and strips tags such as
    `ABCDEF+` from font names.
  - `:color` adds `:fill_color` and `:stroke_color`, and splits words
    where either changes. A color is a list of numbers from `0.0` to
    `1.0`: one for gray, three for red, green and blue, or four for cyan,
    magenta, yellow and black. A color that is not a list of numbers,
    such as a pattern, gives `nil`.
  - `:direction` adds `:upright`, which is `false` for a word that is
    rotated, and `:direction`, the way its characters follow each other:
    `:ltr`, `:rtl`, `:ttb` or `:btt`.

  The word options of `extract_text/3`, such as `:x_tolerance` and
  `:keep_blank_chars`, change how characters are grouped into words.

  Returns `{:error, exception}` if the server cannot read the file or
  process the selection. See `extract_text/3` for pages, areas, word
  options, shared options and errors.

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

    Keep an amount with spaces in it as one word.

      iex> {:ok, %{0 => words}} =
      ...>   PdfExtractor.extract_words("priv/fixtures/fatura.pdf", %{0 => {0, 220, 595, 235}},
      ...>     keep_blank_chars: true
      ...>   )
      ...>
      ...> Enum.map(words, & &1.text)
      ["Trabalho", "1", "1 500,00 €", "1 500,00 €"]

    Find the words printed in white.

      iex> {:ok, %{0 => words}} =
      ...>   PdfExtractor.extract_words("priv/fixtures/fatura.pdf", 0, color: true)
      ...>
      ...> for %{fill_color: [1.0, 1.0, 1.0]} = word <- words, do: word.text
      ["Item", "Quantidade", "Avaliar", "Quantia"]

  """
  @spec extract_words(file_path :: String.t(), pages(), [word_option()]) :: result([word()])
  def extract_words(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_word_opts!(opts)
    call(name, :extract_words, [file_path, pages, word_options(opts)], timeout)
  end

  @doc """
  Reads words and their positions from PDF bytes in memory.

  Returns `{:ok, by_page}` with a list of word maps per page or one list
  per area. Returns `{:error, exception}` if the server cannot read the
  binary or process the selection.

  See `extract_words/3` for the word fields and options, and
  `extract_text/3` for pages, areas, word options, shared options and
  errors.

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
    %{timeout: timeout, name: name} = opts = validate_word_opts!(opts)
    call(name, :extract_words_from_binary, [binary, pages, word_options(opts)], timeout)
  end

  @doc ~S"""
  Reads the blocks of text of a PDF file, such as paragraphs, and returns `{:ok, by_page}`.

  Each page number maps to a list of text boxes. A list of areas gives
  one list per area, with the boxes that are fully inside it. A page or
  area with none gives `[]`.

  This runs the layout analysis of pdfminer. It groups characters into
  lines and lines that sit close together into boxes, then puts the
  boxes in reading order. On a page with columns, the boxes of one
  column come before those of the next. `extract_text/3` reads straight
  across the page instead.

  Each box is a map with these keys.

  - `:text` is the text of the box, with a line break between its lines.
  - `:left`, `:top`, `:right` and `:bottom` are the edges of the box in
    PDF points.
  - `:vertical` is `true` for a box of text that runs down the page.
    Such boxes are only found with `detect_vertical: true`, and come
    after the others.

  ## Layout analysis options

  Leave an option out or pass `nil` to keep its default. The margins are
  shares of the size of a character, so they follow the size of the text.

  - `:line_margin` is how far apart two lines of one box can be. It
    defaults to `0.5`. Raise it to join paragraphs, lower it to split
    them.
  - `:char_margin` is how far apart two characters of one line can be.
    It defaults to `2.0`. Lower it to keep columns that sit close
    together apart.
  - `:word_margin` is the gap from which a space is put between two
    characters. It defaults to `0.1`.
  - `:line_overlap` is how much two characters must overlap in height
    to be on one line. It defaults to `0.5`.
  - `:boxes_flow` sets how the boxes are ordered, from `-1.0`, by
    their horizontal position only, to `1.0`, by their vertical position
    only. It defaults to `0.5`. Pass `false` to order them by the corner
    they start at, from the top of the page down.
  - `:detect_vertical` also looks for text that runs down the page
    when `true`. It defaults to `false`.
  - `:all_texts` also analyses the text inside figures when `true`.
    It defaults to `false`.

  The function also takes `:unicode_norm` and `:area_mode`. See
  `extract_text/3` for these, and for pages, areas, shared options and
  errors. Values of the wrong type raise `ArgumentError`.

  ## Examples

    Read the first paragraphs of a page.

      iex> {:ok, %{5 => boxes}} =
      ...>   PdfExtractor.extract_text_boxes("priv/fixtures/frankenstein-mary-shelley.pdf", 5)
      ...>
      ...> length(boxes)
      5
      iex> boxes |> hd() |> Map.fetch!(:text) |> String.slice(0, 44)
      "Everything must have a beginning, to speak i"

    Join the lines that sit close together into one box.

      iex> area = %{0 => {0, 110, 300, 160}}
      ...> {:ok, %{0 => boxes}} = PdfExtractor.extract_text_boxes("priv/fixtures/fatura.pdf", area)
      ...> Enum.map(boxes, & &1.text)
      ["Projeto de lei para:", "Elixir Company"]
      iex> {:ok, %{0 => [box]}} =
      ...>   PdfExtractor.extract_text_boxes("priv/fixtures/fatura.pdf", area, line_margin: 1)
      ...>
      ...> box
      %{
        text: "Projeto de lei para:\nElixir Company",
        left: 48.0,
        top: 124.14224999999999,
        right: 130.191,
        bottom: 149.64225,
        vertical: false
      }

  """
  @spec extract_text_boxes(file_path :: String.t(), pages(), [text_box_option()]) ::
          result([text_box()])
  def extract_text_boxes(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_text_box_opts!(opts)
    call(name, :extract_text_boxes, [file_path, pages, text_box_options(opts)], timeout)
  end

  @doc """
  Reads the blocks of text of PDF bytes in memory.

  Returns `{:ok, by_page}` with a list of text box maps per page or one
  list per area. Returns `{:error, exception}` if the server cannot read
  the binary or process the selection.

  See `extract_text_boxes/3` for the box fields and options, and
  `extract_text/3` for pages, areas, shared options and errors.

  ## Examples

      iex> content = File.read!("priv/fixtures/fatura.pdf")
      ...> {:ok, %{0 => [box | _]}} = PdfExtractor.extract_text_boxes_from_binary(content, 0)
      ...> box.text
      "Text Example Bill"

  """
  @spec extract_text_boxes_from_binary(binary(), pages(), [text_box_option()]) ::
          result([text_box()])
  def extract_text_boxes_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_text_box_opts!(opts)
    call(name, :extract_text_boxes_from_binary, [binary, pages, text_box_options(opts)], timeout)
  end

  @doc """
  Reads every character and its position from a PDF file and returns `{:ok, by_page}`.

  Each page number maps to a list of characters in the order the PDF draws
  them. A list of areas gives one list per area, with the characters that
  are fully inside it. A page or area with none gives `[]`.

  Use this when words are too coarse, for example to find a superscript by
  its size or to measure the gap between two letters. For most work,
  `extract_words/3` is easier and returns far less data.

  Each character is a map with these keys.

  - `:text` is the character. It can be more than one letter, as for a
    ligature or for text that the PDF gives as ActualText.
  - `:left`, `:top`, `:right` and `:bottom` are the edges of its box in
    PDF points.
  - `:font_name` is the name of its font, without tags such as
    `ABCDEF+`, and `:font_size` its size in points.
  - `:upright` is `false` when the character is rotated.
  - `:fill_color` and `:stroke_color` are lists of numbers from `0.0` to
    `1.0`: one for gray, three for red, green and blue, or four for cyan,
    magenta, yellow and black. A color that is not a list of numbers,
    such as a pattern, gives `nil`.
  - `:mcid` and `:tag` are the number and the name of the marked content
    that the character is in, such as `"P"` for a paragraph. Both are
    `nil` in a PDF without tags.

  Spaces that the PDF draws are characters too. Positions stay relative
  to the page even when you select an area.

  Returns `{:error, exception}` if the server cannot read the file or
  process the selection. See `extract_text/3` for pages, areas, shared
  options and errors.

  ## Examples

    Read the characters of a title.

      iex> {:ok, %{1 => chars}} =
      ...>   PdfExtractor.extract_chars("priv/fixtures/frankenstein-mary-shelley.pdf", %{
      ...>     1 => {0, 0, 612, 190}
      ...>   })
      ...>
      ...> Enum.map_join(chars, & &1.text)
      "Frankenstein"
      iex> hd(chars)
      %{
        text: "F",
        left: 76.99218429199217,
        top: 102.2249957406251,
        right: 86.02218391574218,
        bottom: 132.22499449062502,
        font_name: "LeagueGothic-Regular",
        font_size: 29.999998749999918,
        upright: true,
        fill_color: [0.0, 0.0, 0.0],
        stroke_color: [0.0, 0.0, 0.0],
        mcid: nil,
        tag: nil
      }

  """
  @spec extract_chars(file_path :: String.t(), pages(), [
          option() | reading_option() | area_option()
        ]) :: result([character()])
  def extract_chars(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} =
      opts = validate_opts!(opts, @reading_defaults ++ @area_defaults)

    call(name, :extract_chars, [file_path, pages, source_options(opts)], timeout)
  end

  @doc """
  Reads every character and its position from PDF bytes in memory.

  Returns `{:ok, by_page}` with a list of character maps per page or one
  list per area. Returns `{:error, exception}` if the server cannot read
  the binary or process the selection.

  See `extract_chars/3` for the character fields, and `extract_text/3`
  for pages, areas, shared options and errors.

  ## Examples

      iex> content = File.read!("priv/fixtures/fatura.pdf")
      ...> {:ok, %{0 => chars}} = PdfExtractor.extract_chars_from_binary(content, 0)
      ...> {length(chars), chars |> Enum.take(4) |> Enum.map_join(& &1.text)}
      {249, "FATU"}

  """
  @spec extract_chars_from_binary(binary(), pages(), [option() | reading_option() | area_option()]) ::
          result([character()])
  def extract_chars_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} =
      opts = validate_opts!(opts, @reading_defaults ++ @area_defaults)

    call(name, :extract_chars_from_binary, [binary, pages, source_options(opts)], timeout)
  end

  @doc """
  Lists the images of a PDF file and returns `{:ok, by_page}`.

  Each page number maps to a list of images in the order the PDF draws
  them. A list of areas gives one list per area, with the images that are
  fully inside it. A page or area with none gives `[]`.

  Each image is a map with these keys.

  - `:name` is the name that the page gives the image, such as `"Im0"`.
    It is `nil` for an image that is written inside the page content.
  - `:left`, `:top`, `:right` and `:bottom` are the edges of the box that
    the image is drawn in, in PDF points.
  - `:pixel_width` and `:pixel_height` are the size of the picture
    itself, in pixels.
  - `:bits` is the number of bits for each color part of a pixel.
  - `:color_space` is the name of the color space, such as `"DeviceRGB"`
    or `"DeviceGray"`.
  - `:mask` is `true` for a stencil, an image that only says where to
    paint the current color.
  - `:mcid` and `:tag` are the number and the name of the marked content
    that the image is in, such as `"Figure"`. Both are `nil` in a PDF
    without tags. See `extract_structure_tree/3`.

  A value that the PDF does not give is `nil`.

  The result describes each image but does not hold the picture. To get
  the picture, pass the box of the image as an area to `render_pages/3`.
  That draws that part of the page, with anything that is drawn over the
  image.

  Returns `{:error, exception}` if the server cannot read the file or
  process the selection. See `extract_text/3` for pages, areas, shared
  options and errors.

  ## Examples

    List the images of a page.

      iex> PdfExtractor.extract_images("priv/fixtures/frankenstein-mary-shelley.pdf", 0)
      {:ok,
       %{
         0 => [
           %{
             name: "Image0",
             left: 0.0,
             top: 0.0,
             right: 612.0,
             bottom: 792.0,
             pixel_width: 1600,
             pixel_height: 2400,
             bits: 8,
             color_space: "DeviceRGB",
             mask: false,
             mcid: nil,
             tag: nil
           }
         ]
       }}

    Render an image at the size of its picture.

      iex> file = "priv/fixtures/frankenstein-mary-shelley.pdf"
      ...> {:ok, %{1 => [image]}} = PdfExtractor.extract_images(file, 1)
      ...> box = {image.left, image.top, image.right, image.bottom}
      ...>
      ...> {:ok, %{1 => png}} =
      ...>   PdfExtractor.render_pages(file, %{1 => box}, width: image.pixel_width)
      ...>
      ...> <<_::binary-size(16), width::32, height::32, _::binary>> = png
      ...> {width, height}
      {170, 135}

  """
  @spec extract_images(file_path :: String.t(), pages(), [option() | area_option()]) ::
          result([image()])
  def extract_images(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts, @area_defaults)
    call(name, :extract_images, [file_path, pages, source_options(opts)], timeout)
  end

  @doc """
  Lists the images of PDF bytes in memory.

  Returns `{:ok, by_page}` with a list of image maps per page or one list
  per area. Returns `{:error, exception}` if the server cannot read the
  binary or process the selection.

  See `extract_images/3` for the image fields, and `extract_text/3` for
  pages, areas, shared options and errors.

  ## Examples

      iex> content = File.read!("priv/fixtures/frankenstein-mary-shelley.pdf")
      ...> {:ok, %{1 => [image]}} = PdfExtractor.extract_images_from_binary(content, 1)
      ...> {image.name, image.pixel_width, image.pixel_height}
      {"X5", 170, 135}

  """
  @spec extract_images_from_binary(binary(), pages(), [option() | area_option()]) ::
          result([image()])
  def extract_images_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts, @area_defaults)
    call(name, :extract_images_from_binary, [binary, pages, source_options(opts)], timeout)
  end

  @doc """
  Reads the lines, rectangles and curves drawn on a PDF file and returns `{:ok, by_page}`.

  Each page number maps to a list of shapes: first the lines, then the
  rectangles, then the curves, each group in the order the PDF draws it.
  A list of areas gives one list per area, with the shapes that are fully
  inside it. A page or area with none gives `[]`.

  Each shape is a map with these keys.

  - `:type` is `:line` for a straight line, `:rect` for a rectangle and
    `:curve` for any other path.
  - `:left`, `:top`, `:right` and `:bottom` are the edges of the box
    around it in PDF points. A line that runs straight across or down
    has a box with no height or no width.
  - `:stroke` is `true` when its outline is drawn and `:fill` when its
    inside is painted.
  - `:line_width` is the width of the outline in points.
  - `:stroke_color` and `:fill_color` are lists of numbers from `0.0` to
    `1.0`, as for words, or `nil`. A color counts only when `:stroke` or
    `:fill` is `true`.
  - `:points` is the list of points the shape goes through, each as
    `{x, y}` in PDF points from the top left of the page. For a curve,
    these are the points where each of its parts ends, and the box goes
    around those points. A bend between two of them can reach outside it.
  - `:mcid` and `:tag` are the number and the name of the marked content
    that the shape is in. Both are `nil` in a PDF without tags.

  These are the shapes that `extract_tables/3` builds tables from. Use
  them to see why a table is found or missed, or to pass their edges as
  `:explicit_vertical_lines` and `:explicit_horizontal_lines`.

  Returns `{:error, exception}` if the server cannot read the file or
  process the selection. See `extract_text/3` for pages, areas, shared
  options and errors.

  ## Examples

    Count the shapes of each type on a page.

      iex> {:ok, %{0 => shapes}} = PdfExtractor.extract_shapes("priv/fixtures/fatura.pdf", 0)
      ...> Enum.frequencies_by(shapes, & &1.type)
      %{curve: 3, rect: 2}

    Read one of the rectangles behind the header of a table.

      iex> {:ok, %{0 => [rect | _]}} = PdfExtractor.extract_shapes("priv/fixtures/fatura.pdf", 0)
      ...> rect
      %{
        type: :rect,
        left: 357.75,
        top: 190.5,
        right: 432.75,
        bottom: 211.5,
        line_width: 0.0,
        stroke: false,
        fill: true,
        stroke_color: [0.0],
        fill_color: [0.22745098, 0.22745098, 0.22745098],
        points: [{357.75, 190.5}, {432.75, 190.5}, {432.75, 211.5}, {357.75, 211.5}],
        mcid: nil,
        tag: nil
      }

  """
  @spec extract_shapes(file_path :: String.t(), pages(), [option() | area_option()]) ::
          result([shape()])
  def extract_shapes(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts, @area_defaults)
    call(name, :extract_shapes, [file_path, pages, source_options(opts)], timeout)
  end

  @doc """
  Reads the lines, rectangles and curves drawn on PDF bytes in memory.

  Returns `{:ok, by_page}` with a list of shape maps per page or one list
  per area. Returns `{:error, exception}` if the server cannot read the
  binary or process the selection.

  See `extract_shapes/3` for the shape fields, and `extract_text/3` for
  pages, areas, shared options and errors.

  ## Examples

      iex> content = File.read!("priv/fixtures/fatura.pdf")
      ...> {:ok, %{1 => shapes}} = PdfExtractor.extract_shapes_from_binary(content, 1)
      ...> Enum.frequencies_by(shapes, & &1.type)
      %{curve: 2, line: 2, rect: 735}

  """
  @spec extract_shapes_from_binary(binary(), pages(), [option() | area_option()]) ::
          result([shape()])
  def extract_shapes_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts, @area_defaults)
    call(name, :extract_shapes_from_binary, [binary, pages, source_options(opts)], timeout)
  end

  @doc """
  Reads the annotations of a PDF file and returns `{:ok, by_page}`.

  Annotations are what a PDF adds on top of the page: links, notes,
  highlights, form fields and more. Each page number maps to a list of
  annotations in the order the PDF lists them. A list of areas gives one
  list per area, with the annotations that are fully inside it. A page or
  area with none gives `[]`.

  Each annotation is a map with these keys.

  - `:subtype` is the kind of annotation as the PDF names it, such as
    `"Link"`, `"Text"` for a note, `"Highlight"` or `"Widget"` for a
    form field.
  - `:uri` is the address that a link opens. A link to another page of
    the same document has no address.
  - `:title` is the title of the annotation. Most PDF writers put the
    author there.
  - `:contents` is the text of the annotation, such as the words of a
    note.
  - `:left`, `:top`, `:right` and `:bottom` are the edges of its box in
    PDF points.

  A key is `nil` when the annotation does not have that value. To get
  only the links that open an address, use `extract_hyperlinks/3`.

  Returns `{:error, exception}` if the server cannot read the file or
  process the selection. See `extract_text/3` for pages, areas, shared
  options and errors.

  ## Examples

    Read the notes that people left on a page.

      iex> {:ok, %{0 => annotations}} =
      ...>   PdfExtractor.extract_annotations("priv/fixtures/annotations.pdf", 0)
      ...>
      ...> for %{subtype: "Text"} = note <- annotations, do: {note.title, note.contents}
      [{"José", "Check the total: 25,59 €"}]

    Count the annotations of each kind.

      iex> {:ok, %{0 => annotations}} =
      ...>   PdfExtractor.extract_annotations("priv/fixtures/annotations.pdf", 0)
      ...>
      ...> Enum.frequencies_by(annotations, & &1.subtype)
      %{"Highlight" => 1, "Link" => 3, "Text" => 1}

  """
  @spec extract_annotations(file_path :: String.t(), pages(), [option() | area_option()]) ::
          result([annotation()])
  def extract_annotations(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts, @area_defaults)
    call(name, :extract_annotations, [file_path, pages, source_options(opts)], timeout)
  end

  @doc """
  Reads the annotations of PDF bytes in memory.

  Returns `{:ok, by_page}` with a list of annotation maps per page or one
  list per area. Returns `{:error, exception}` if the server cannot read
  the binary or process the selection.

  See `extract_annotations/3` for the annotation fields, and
  `extract_text/3` for pages, areas, shared options and errors.

  ## Examples

      iex> content = File.read!("priv/fixtures/annotations.pdf")
      ...> {:ok, %{1 => [link]}} = PdfExtractor.extract_annotations_from_binary(content, 1)
      ...> {link.subtype, link.uri}
      {"Link", "https://github.com/nelsonmestevao/pdf_extractor"}

  """
  @spec extract_annotations_from_binary(binary(), pages(), [option() | area_option()]) ::
          result([annotation()])
  def extract_annotations_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts, @area_defaults)
    call(name, :extract_annotations_from_binary, [binary, pages, source_options(opts)], timeout)
  end

  @doc """
  Reads the links of a PDF file that open an address, and returns `{:ok, by_page}`.

  Each page number maps to a list of links. A list of areas gives one list
  per area, with the links that are fully inside it. A page or area with
  none gives `[]`.

  Each link is an annotation map, as in `extract_annotations/3`, whose
  `:uri` is the address, such as `"https://example.com"` or
  `"mailto:hello@example.com"`. Its box covers the part of the page that
  a reader clicks. Pass the box as an area to `extract_text/3` to read
  the text of the link.

  Links to another page of the same document have no address and are
  left out. Addresses that are only written in the text of a page are
  not links. Use `search/4` to find those.

  Returns `{:error, exception}` if the server cannot read the file or
  process the selection. See `extract_text/3` for pages, areas, shared
  options and errors.

  ## Examples

    List the addresses that each page links to.

      iex> {:ok, pages} = PdfExtractor.extract_hyperlinks("priv/fixtures/annotations.pdf")
      ...> Map.new(pages, fn {page, links} -> {page, Enum.map(links, & &1.uri)} end)
      %{
        0 => ["https://hexdocs.pm/pdf_extractor", "mailto:hello@example.com"],
        1 => ["https://github.com/nelsonmestevao/pdf_extractor"]
      }

    Read the text of a link.

      iex> file = "priv/fixtures/annotations.pdf"
      ...> {:ok, %{0 => [link | _]}} = PdfExtractor.extract_hyperlinks(file, 0)
      ...> PdfExtractor.extract_text(file, %{0 => {link.left, link.top, link.right, link.bottom}})
      {:ok, %{0 => "Read the docs"}}

  """
  @spec extract_hyperlinks(file_path :: String.t(), pages(), [option() | area_option()]) ::
          result([annotation()])
  def extract_hyperlinks(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts, @area_defaults)
    call(name, :extract_hyperlinks, [file_path, pages, source_options(opts)], timeout)
  end

  @doc """
  Reads the links of PDF bytes in memory that open an address.

  Returns `{:ok, by_page}` with a list of links per page or one list per
  area. Returns `{:error, exception}` if the server cannot read the binary
  or process the selection.

  See `extract_hyperlinks/3` for the links, and `extract_text/3` for
  pages, areas, shared options and errors.

  ## Examples

      iex> content = File.read!("priv/fixtures/annotations.pdf")
      ...> {:ok, %{1 => [link]}} = PdfExtractor.extract_hyperlinks_from_binary(content, 1)
      ...> link.uri
      "https://github.com/nelsonmestevao/pdf_extractor"

  """
  @spec extract_hyperlinks_from_binary(binary(), pages(), [option() | area_option()]) ::
          result([annotation()])
  def extract_hyperlinks_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts, @area_defaults)
    call(name, :extract_hyperlinks_from_binary, [binary, pages, source_options(opts)], timeout)
  end

  @doc """
  Finds tables in a PDF file and returns `{:ok, by_page}`.

  Each page number maps to a list of tables. A list of areas gives one
  table list per area. If no tables match, the list is empty.

  Each table is a map with `:rows` and the edges of its box in PDF points
  (`:left`, `:top`, `:right` and `:bottom`). Each row lists cells from left
  to right. A cell holds a string. An empty cell gives `""`. A position
  where `pdfplumber` found no cell gives `nil`.

  Returns `{:error, exception}` if the server cannot read the file or
  process the selection. See `extract_text/3` for pages, areas, shared
  options and errors.

  ## Table borders

  Use `:vertical_strategy` to find columns and `:horizontal_strategy` to
  find rows. Both default to `:lines`. Each accepts one of four values.

  - `:lines` uses drawn lines and the sides of rectangles.
  - `:lines_strict` uses drawn lines and ignores the sides of rectangles.
  - `:text` uses word alignment to find borders.
  - `:explicit` uses only the lines you give.

  Any other strategy raises `ArgumentError`.

  Give your own lines with `:explicit_vertical_lines`, a list of x
  positions, and `:explicit_horizontal_lines`, a list of y positions. Both
  are in PDF points from the top left of the page. Each line runs across
  the whole page or area. The `:explicit` strategy needs two or more lines
  and raises `ArgumentError` with fewer. With the other strategies, your
  lines add to the ones they find.

  ## Tuning

  These options change how lines become cells. Each takes a number of
  zero or more, in PDF points. Leave an option out or pass `nil` to keep
  its default. Any other value raises `ArgumentError`.

  - `:snap_tolerance` moves lines this close to each other onto one line.
    It defaults to `3`. `:snap_x_tolerance` sets it for vertical lines only
    and `:snap_y_tolerance` for horizontal lines only.
  - `:join_tolerance` joins two pieces of the same line when their ends
    are this close. It defaults to `3`. `:join_x_tolerance` sets it for
    horizontal lines only and `:join_y_tolerance` for vertical lines only.
  - `:edge_min_length` drops lines shorter than this, after the snap and
    the join. It defaults to `3`.
  - `:edge_min_length_prefilter` drops drawn lines shorter than this
    before the snap and the join. It defaults to `1`.
  - `:intersection_tolerance` counts two lines as crossing when they
    come this close. It defaults to `3`. `:intersection_x_tolerance` and
    `:intersection_y_tolerance` set it for one direction only.

  Two more options apply to the `:text` strategy. Each takes an integer
  of zero or more.

  - `:min_words_vertical` sets how many words must line up to make a
    vertical line. It defaults to `3`.
  - `:min_words_horizontal` sets how many words must line up to make a
    horizontal line. It defaults to `1`.

  ## Text options

  The word options of `extract_text/3` work for tables under a `text_`
  prefix, such as `:text_x_tolerance`, `:text_keep_blank_chars` and
  `:text_split_at_punctuation`. They apply to the words that the `:text`
  strategy lines up and to the text of each cell.

  These layout options apply to the text of each cell: `:text_layout`,
  `:text_x_density`, `:text_y_density`, `:text_x_shift`, `:text_y_shift`,
  `:text_line_dir_render` and `:text_char_dir_render`. With
  `text_layout: true`, each cell keeps the spaces and line breaks that
  show where its text sits.

  ## Cell boxes

  Set `:cells` to `true` to add `:cells` to each table. It holds the box
  of each cell as `{left, top, right, bottom}`, in the same order as
  `:rows`. A position with no cell gives `nil`. Pass a box as an area to
  read or render that cell. The default is `false`, and any other value
  raises `ArgumentError`.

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

    Give the lines yourself when the rows have no borders.

      iex> PdfExtractor.extract_tables("priv/fixtures/fatura.pdf", 0,
      ...>   vertical_strategy: :explicit,
      ...>   horizontal_strategy: :explicit,
      ...>   explicit_vertical_lines: [29.25, 357.75, 432.75, 507.75, 582.75],
      ...>   explicit_horizontal_lines: [190.5, 211.5, 235, 252]
      ...> )
      {:ok,
       %{
         0 => [
           %{
             rows: [
               ["Item", "Quantidade", "Avaliar", "Quantia"],
               ["Trabalho", "1", "1 500,00 €", "1 500,00 €"],
               ["Mais trabalho", "1", "25,59 €", "25,59 €"]
             ],
             left: 29.25,
             top: 190.5,
             right: 582.75,
             bottom: 252.0
           }
         ]
       }}

    Get the box of each cell.

      iex> {:ok, %{0 => [table]}} =
      ...>   PdfExtractor.extract_tables("priv/fixtures/fatura.pdf", 0, cells: true)
      ...>
      ...> table.cells
      [
        [
          {29.25, 190.5, 357.75, 211.5},
          {357.75, 190.5, 432.75, 211.5},
          {432.75, 190.5, 507.75, 211.5},
          {507.75, 190.5, 582.75, 211.5}
        ]
      ]

  """
  @spec extract_tables(file_path :: String.t(), pages(), [table_option()]) :: result([table()])
  def extract_tables(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_table_opts!(opts)
    call(name, :extract_tables, [file_path, pages, table_options(opts)], timeout)
  end

  @doc """
  Finds tables in PDF bytes in memory.

  Returns `{:ok, by_page}` with a list of table maps per page or one list
  per area. Returns `{:error, exception}` if the server cannot read the
  binary or process the selection.

  See `extract_tables/3` for rows, cell values, border strategies, tuning
  and cell boxes, and `extract_text/3` for pages, areas, shared options
  and errors.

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
    %{timeout: timeout, name: name} = opts = validate_table_opts!(opts)
    call(name, :extract_tables_from_binary, [binary, pages, table_options(opts)], timeout)
  end

  @doc """
  Reads page sizes, edges and rotations from a PDF file and returns `{:ok, by_page}`.

  The map for each page gives its `:width` and `:height` in PDF points,
  its `:rotation` in degrees, and its `:left`, `:top`, `:right` and
  `:bottom` edges. To count the pages, omit `pages` and call
  `map_size/1` on the returned map.

  The edges are the frame that areas and positions use, so read them before
  you choose an area for extraction or rendering. The top left corner is
  `0, 0` on most pages, but a page can start at other coordinates, even
  negative ones. The box of a whole page is `{left, top, right, bottom}`.

  Returns `{:error, exception}` if the server cannot read the PDF. An area
  map gives `{:error, %FunctionClauseError{}}`. See `extract_text/3` for
  page numbers, shared options and errors.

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
    %{timeout: timeout, name: name} = opts = validate_opts!(opts)
    call(name, :extract_page_info, [file_path, pages, source_options(opts)], timeout)
  end

  @doc """
  Reads page sizes, edges and rotations from PDF bytes in memory.

  Returns `{:ok, by_page}` with the width, height, rotation and edges of
  each selected page as in `extract_page_info/3`. Returns `{:error, exception}`
  if the server cannot read the binary. An area map gives
  `{:error, %FunctionClauseError{}}`.

  See `extract_text/3` for page numbers, shared options and errors.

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
    %{timeout: timeout, name: name} = opts = validate_opts!(opts)
    call(name, :extract_page_info_from_binary, [binary, pages, source_options(opts)], timeout)
  end

  @doc """
  Renders pages or areas of a PDF file as PNG images.

  Returns `{:ok, by_page}`. Each page number maps to a PNG binary or, for
  a list of areas, a list of PNG binaries. Each image uses up to 256 colors.

  Returns `{:error, exception}` if the server cannot open the PDF or render
  the selection. See `extract_text/3` for pages, areas, shared options and errors.

  Renders run one at a time across all servers, because PDFium, the library
  that draws the images, is not thread-safe. The time a call waits for its
  turn counts toward its `:timeout`.

  ## Image options

  - `:width` sets the width of each page or area in pixels. Use a positive
    integer. The height scales with the width.
  - `:height` sets the height of each page or area in pixels. Use a positive
    integer. The width scales with the height.
  - `:resolution` sets the number of pixels per inch. Use a positive number.
    If you omit all size options, the default is 72 pixels per inch.
  - `:antialias` smooths the edges of text and lines when `true`. It defaults
    to `false`.

  Passing more than one of `:width`, `:height` and `:resolution`, an invalid
  size or a non-boolean `:antialias` raises `ArgumentError`.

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

    call(name, :render_pages, [file_path, pages, render_options(opts)], timeout)
  end

  @doc """
  Renders pages or areas from PDF bytes in memory as PNG images.

  Returns `{:ok, by_page}` with one PNG binary per page or a list of PNG
  binaries for a list of areas. Returns `{:error, exception}` if the server
  cannot open the binary or render the selection.

  See `render_pages/3` for image options and `extract_text/3` for pages,
  areas, shared options and errors.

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

    call(name, :render_pages_from_binary, [binary, pages, render_options(opts)], timeout)
  end

  @doc """
  Renders pages of a PDF file as PNG images with what the table finder sees drawn on top.

  Use it to see why `extract_tables/3` finds a table, misses it or splits
  it. Each image shows the page or area, and on top of it:

  - a red line for each edge that the table finder uses,
  - a blue circle where two edges cross,
  - a light blue fill for each cell of a table that it found. A box
    with one cell is not a table, so it gets no fill.

  Returns `{:ok, by_page}` with one PNG binary per page, or one per area
  for a list of areas.

  The function takes the options of `extract_tables/3`, so that the image
  shows what a call with the same options works from. `:cells` and the
  options for the text of cells change nothing here. It also takes the
  image options of `render_pages/3`: `:width`, `:height`, `:resolution`
  and `:antialias`.

  Returns `{:error, exception}` if the server cannot read the file or
  draw the selection. See `extract_text/3` for pages, areas, shared
  options and errors.

  ## Examples

    See the edges of the default strategy.

      iex> {:ok, %{0 => png}} = PdfExtractor.render_table_finder("priv/fixtures/fatura.pdf", 0)
      ...> <<signature::binary-size(8), _::binary-size(8), width::32, height::32, _::binary>> = png
      ...> {signature, width, height}
      {<<137, 80, 78, 71, 13, 10, 26, 10>>, 612, 792}

    Look closely at one part of the page with other settings.

      iex> {:ok, %{0 => png}} =
      ...>   PdfExtractor.render_table_finder(
      ...>     "priv/fixtures/fatura.pdf",
      ...>     %{0 => {0, 180, 612, 260}},
      ...>     vertical_strategy: :text,
      ...>     horizontal_strategy: :text,
      ...>     width: 1224
      ...>   )
      ...>
      ...> <<_::binary-size(16), width::32, height::32, _::binary>> = png
      ...> {width, height}
      {1224, 160}

  """
  @spec render_table_finder(file_path :: String.t(), pages(), [render_option() | table_option()]) ::
          result(binary())
  def render_table_finder(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_table_finder_opts!(opts)
    call(name, :render_table_finder, [file_path, pages, table_finder_options(opts)], timeout)
  end

  @doc """
  Renders pages of PDF bytes in memory with what the table finder sees drawn on top.

  Returns `{:ok, by_page}` with one PNG binary per page, or one per area
  for a list of areas. Returns `{:error, exception}` if the server cannot
  read the binary or draw the selection.

  See `render_table_finder/3` for what the image shows and its options,
  and `extract_text/3` for pages, areas, shared options and errors.

  ## Examples

      iex> content = File.read!("priv/fixtures/fatura.pdf")
      ...> {:ok, %{0 => png}} = PdfExtractor.render_table_finder_from_binary(content, 0, width: 306)
      ...> <<_::binary-size(16), width::32, height::32, _::binary>> = png
      ...> {width, height}
      {306, 396}

  """
  @spec render_table_finder_from_binary(binary(), pages(), [render_option() | table_option()]) ::
          result(binary())
  def render_table_finder_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_table_finder_opts!(opts)

    call(
      name,
      :render_table_finder_from_binary,
      [binary, pages, table_finder_options(opts)],
      timeout
    )
  end

  @doc """
  Reads the structure tree of a tagged PDF file and returns `{:ok, by_page}`.

  A tagged PDF says what each part of a page is: a heading, a paragraph,
  a figure, a table cell. The tags form a tree. Screen readers use it,
  and it gives the reading order that the author meant.

  Each page number maps to the list of the top elements that have
  content on that page. A page with no tagged content, and any page of a
  PDF without tags, gives `[]`.

  Pass a page number or a list of page numbers. The function does not
  take areas.

  Each element is a map with these keys.

  - `:type` is the tag of the element, such as `"Document"`, `"H1"`,
    `"P"`, `"Figure"` or `"Table"`.
  - `:children` is the list of the elements inside it, in reading order.
  - `:mcids` is the list of the numbers of the marked content that the
    element holds on this page. `extract_chars/3`, `extract_images/3`
    and `extract_shapes/3` give the same number as `:mcid`, so you can
    find the content of an element.
  - `:alt_text` is the text that describes the element, as for a figure.
  - `:actual_text` is the text that the element stands for.
  - `:lang` is the language of the element, such as `"en-GB"`.
  - `:title` and `:id` are the title and the identifier of the element.

  A value that the PDF does not give is `nil`.

  Returns `{:error, exception}` if the server cannot read the file. See
  `extract_text/3` for shared options and errors.

  ## Examples

    Read the tags of a page.

      iex> {:ok, %{0 => [document]}} =
      ...>   PdfExtractor.extract_structure_tree("priv/fixtures/tagged.pdf", 0)
      ...>
      ...> document.type
      "Document"
      iex> Enum.map(document.children, &{&1.type, &1.mcids})
      [{"H1", [0]}, {"P", [1]}, {"Figure", [2]}, {"Sect", []}]

    Read the text of the heading.

      iex> {:ok, %{0 => [document]}} =
      ...>   PdfExtractor.extract_structure_tree("priv/fixtures/tagged.pdf", 0)
      ...>
      ...> heading = Enum.find(document.children, &(&1.type == "H1"))
      ...> {:ok, %{0 => chars}} = PdfExtractor.extract_chars("priv/fixtures/tagged.pdf", 0)
      ...> chars |> Enum.filter(&(&1.mcid in heading.mcids)) |> Enum.map_join(& &1.text)
      "Annual report"

    Read the description of a figure.

      iex> {:ok, %{0 => [document]}} =
      ...>   PdfExtractor.extract_structure_tree("priv/fixtures/tagged.pdf", 0)
      ...>
      ...> Enum.find(document.children, &(&1.type == "Figure"))
      %{
        type: "Figure",
        id: nil,
        title: nil,
        lang: nil,
        alt_text: "A blue box that stands for a chart",
        actual_text: nil,
        mcids: [2],
        children: []
      }

  """
  @spec extract_structure_tree(file_path :: String.t(), page() | [page()], [option()]) ::
          {:ok, %{optional(page()) => [structure_element()]}} | {:error, Exception.t()}
  def extract_structure_tree(file_path, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts)
    call(name, :extract_structure_tree, [file_path, pages, source_options(opts)], timeout)
  end

  @doc """
  Reads the structure tree of tagged PDF bytes in memory.

  Returns `{:ok, by_page}` with a list of elements per page. Returns
  `{:error, exception}` if the server cannot read the binary.

  See `extract_structure_tree/3` for the element fields, and
  `extract_text/3` for shared options and errors.

  ## Examples

      iex> content = File.read!("priv/fixtures/tagged.pdf")
      ...> {:ok, %{1 => [document]}} = PdfExtractor.extract_structure_tree_from_binary(content, 1)
      ...> Enum.map(document.children, & &1.type)
      ["H2", "P"]

  """
  @spec extract_structure_tree_from_binary(binary(), page() | [page()], [option()]) ::
          {:ok, %{optional(page()) => [structure_element()]}} | {:error, Exception.t()}
  def extract_structure_tree_from_binary(binary, pages \\ [], opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts)

    call(
      name,
      :extract_structure_tree_from_binary,
      [binary, pages, source_options(opts)],
      timeout
    )
  end

  @doc """
  Reads document metadata from a PDF file and returns `{:ok, metadata}`.

  The map uses string keys such as `"Creator"` and `"CreationDate"`. The
  fields depend on the file. Dates stay in PDF format. A file with no
  metadata gives `{:ok, %{}}`.

  Pass options as the second argument. Returns `{:error, exception}` if the
  server cannot open the file or read its metadata. See `extract_text/3`
  for shared options and errors.

  A value that cannot be read is `nil`. Pass `strict: true` to get
  `{:error, exception}` for such a file instead. It defaults to `false`.

  ## Examples

      iex> PdfExtractor.extract_metadata("priv/fixtures/frankenstein-mary-shelley.pdf")
      {:ok, %{"CreationDate" => "D:20260403141150", "Creator" => "PDFium", "Producer" => "PDFium"}}

      iex> PdfExtractor.extract_metadata("priv/fixtures/actual-text.pdf")
      {:ok, %{}}

  """
  @spec extract_metadata(file_path :: String.t(), [option() | {:strict, boolean()}]) ::
          {:ok, %{optional(String.t()) => term()}} | {:error, Exception.t()}
  def extract_metadata(file_path, opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts, strict: false)
    call(name, :extract_metadata, [file_path, source_options(opts)], timeout)
  end

  @doc """
  Reads document metadata from PDF bytes in memory.

  Returns `{:ok, metadata}` with the same string keys as `extract_metadata/2`.
  The map can be empty. Returns `{:error, exception}` if the server cannot
  open the binary or read its metadata.

  Pass options as the second argument. See `extract_text/3` for shared
  options and errors.

  ## Examples

      iex> content = File.read!("priv/fixtures/frankenstein-mary-shelley.pdf")
      ...> PdfExtractor.extract_metadata_from_binary(content)
      {:ok, %{"CreationDate" => "D:20260403141150", "Creator" => "PDFium", "Producer" => "PDFium"}}

  """
  @spec extract_metadata_from_binary(binary(), [option() | {:strict, boolean()}]) ::
          {:ok, %{optional(String.t()) => term()}} | {:error, Exception.t()}
  def extract_metadata_from_binary(binary, opts \\ []) do
    %{timeout: timeout, name: name} = opts = validate_opts!(opts, strict: false)
    call(name, :extract_metadata_from_binary, [binary, source_options(opts)], timeout)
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
    defaults =
      [timeout: @default_timeout, name: __MODULE__, password: nil] ++
        @repair_defaults ++ extra_defaults

    if not Keyword.keyword?(opts) do
      raise ArgumentError, "expected the options to be a keyword list"
    end

    case Keyword.validate(opts, defaults) do
      {:ok, opts} ->
        Enum.each(opts, fn {key, value} -> validate_opt!(key, value, defaults[key]) end)
        password = opts[:password]
        %{Map.new(opts) | password: fn -> password end}

      {:error, keys} ->
        allowed = Keyword.keys(defaults)
        kind = if keys -- allowed == [], do: "duplicate", else: "unknown"

        raise ArgumentError,
              "#{kind} keys #{inspect(keys)}, the allowed keys are: #{inspect(allowed)}"
    end
  end

  defp validate_opt!(:password, password, _default) when is_binary(password) or is_nil(password), do: :ok

  defp validate_opt!(:password, _password, _default) do
    raise ArgumentError, "expected :password to be a string or nil"
  end

  # An option whose default is `nil` can be set to `nil`, to leave it out.
  defp validate_opt!(_key, nil, nil), do: :ok

  defp validate_opt!(key, value, _default) do
    type = Map.get(@option_types, key)

    if type && not valid_opt?(type, value) do
      raise ArgumentError,
            "expected #{inspect(key)} to be #{describe_type(type)}, got: #{inspect(value)}"
    end

    :ok
  end

  defp valid_opt?(:boolean, value), do: is_boolean(value)
  defp valid_opt?(:positive_integer, value), do: is_integer(value) and value > 0
  defp valid_opt?(:positive_number, value), do: is_number(value) and value > 0
  defp valid_opt?(:count, value), do: is_integer(value) and value >= 0
  defp valid_opt?(:distance, value), do: is_number(value) and value >= 0
  defp valid_opt?(:number, value), do: is_number(value)
  defp valid_opt?(:string, value), do: is_binary(value) and String.valid?(value)

  defp valid_opt?(:flow, value), do: value == false or (is_number(value) and value >= -1 and value <= 1)

  defp valid_opt?(:numbers, value), do: is_list(value) and Enum.all?(value, &is_number/1)

  defp valid_opt?(:punctuation, value) do
    is_boolean(value) or (is_binary(value) and String.valid?(value))
  end

  defp valid_opt?({:one_of, values}, value), do: value in values

  defp describe_type(:boolean), do: "a boolean"
  defp describe_type(:positive_integer), do: "a positive integer"
  defp describe_type(:positive_number), do: "a positive number"
  defp describe_type(:count), do: "an integer of zero or more"
  defp describe_type(:distance), do: "a number of zero or more"
  defp describe_type(:number), do: "a number"
  defp describe_type(:string), do: "a string"
  defp describe_type(:flow), do: "a number from -1 to 1, or false"
  defp describe_type(:numbers), do: "a list of numbers"
  defp describe_type(:punctuation), do: "a boolean or a string"
  defp describe_type({:one_of, values}), do: "one of #{inspect(values)}"

  defp validate_search_opts!(pattern, opts) do
    if not (is_binary(pattern) and String.valid?(pattern)) do
      raise ArgumentError, "expected the pattern to be a string"
    end

    validate_text_opts!(opts, regex: false, case_sensitive: true, main_group: 0)
  end

  defp search_options(pattern, opts) do
    opts
    |> Map.take([:regex, :case_sensitive, :main_group])
    |> Map.merge(text_options(opts))
    |> Map.put(:pattern, pattern)
  end

  defp validate_text_opts!(opts, extra_defaults \\ []) do
    opts =
      validate_opts!(
        opts,
        @text_defaults ++ @reading_defaults ++ @area_defaults ++ extra_defaults
      )

    for {points, chars} <- [
          layout_width: :layout_width_chars,
          layout_height: :layout_height_chars
        ],
        opts[points] && opts[chars] do
      raise ArgumentError, "#{inspect(points)} and #{inspect(chars)} cannot be given together"
    end

    opts
  end

  defp text_options(opts), do: Map.put(source_options(opts), :text, given(opts, @text_keys))

  defp validate_word_opts!(opts) do
    validate_opts!(
      opts,
      [font: false, color: false, direction: false] ++
        @word_defaults ++ @reading_defaults ++ @area_defaults
    )
  end

  defp word_options(opts) do
    opts
    |> Map.take([:font, :color, :direction])
    |> Map.put(:words, given(opts, @word_keys))
    |> Map.merge(source_options(opts))
  end

  # What every call says about the document and the selection: the password, the settings to open
  # the PDF with, the tolerance for dropping doubled characters, and how an area picks its content.
  defp source_options(opts) do
    %{
      password: opts.password,
      open: open_settings(opts),
      dedupe: if(opts[:dedupe_chars], do: opts[:dedupe_tolerance] || 1),
      area_mode: Map.get(opts, :area_mode, :within)
    }
  end

  defp open_settings(opts) do
    repair = if opts.repair, do: given(opts, [:repair, :repair_setting, :gs_path]), else: %{}
    form = opts[:unicode_norm]

    repair
    |> put_setting(:unicode_norm, form && form |> Atom.to_string() |> String.upcase())
    |> put_setting(:strict_metadata, opts[:strict] || nil)
  end

  defp put_setting(settings, _key, nil), do: settings
  defp put_setting(settings, key, value), do: Map.put(settings, key, value)

  defp validate_text_box_opts!(opts) do
    analysis = Enum.map(@layout_analysis, fn {key, _type} -> {key, nil} end)
    validate_opts!(opts, [unicode_norm: nil] ++ @area_defaults ++ analysis)
  end

  # pdfminer builds the boxes only when it gets layout settings, even an empty map. `false` turns
  # the ordering by flow off, which pdfminer spells `None`.
  defp text_box_options(opts) do
    analysis =
      for {key, _type} <- @layout_analysis, not is_nil(opts[key]), into: %{} do
        {key, if(key == :boxes_flow and opts[key] == false, do: nil, else: opts[key])}
      end

    source = source_options(opts)
    %{source | open: Map.put(source.open, :laparams, analysis)}
  end

  # The options that were set, to pass to pdfplumber. It fills in the rest.
  defp given(opts, keys) do
    for key <- keys, not is_nil(opts[key]), into: %{}, do: {key, opts[key]}
  end

  defp validate_table_opts!(opts) do
    opts
    |> validate_opts!(@table_defaults ++ @reading_defaults ++ @area_defaults)
    |> validate_explicit_lines!()
  end

  defp validate_explicit_lines!(opts) do
    for {strategy, lines} <- [
          vertical_strategy: :explicit_vertical_lines,
          horizontal_strategy: :explicit_horizontal_lines
        ],
        opts[strategy] == :explicit and length(opts[lines] || []) < 2 do
      raise ArgumentError,
            "expected #{inspect(lines)} to have two or more positions when #{inspect(strategy)} is :explicit"
    end

    opts
  end

  defp table_options(opts) do
    cell_text =
      for {key, _type} <- @table_cell_settings, not is_nil(opts[key]), into: %{} do
        "text_" <> name = Atom.to_string(key)
        {String.to_existing_atom(name), opts[key]}
      end

    Map.merge(source_options(opts), %{
      settings: given(opts, @table_settings),
      cell_text: cell_text,
      cells: opts.cells
    })
  end

  defp validate_render_opts!(opts, extra_defaults \\ []) do
    opts = validate_opts!(opts, @render_defaults ++ extra_defaults)

    case Enum.filter([:width, :height, :resolution], &opts[&1]) do
      [_one, _two | _more] = sizes ->
        raise ArgumentError,
              Enum.map_join(sizes, " and ", &inspect/1) <> " cannot be given together"

      _one_or_none ->
        opts
    end
  end

  defp validate_table_finder_opts!(opts) do
    opts
    |> validate_render_opts!(@table_defaults ++ @reading_defaults ++ @area_defaults)
    |> validate_explicit_lines!()
  end

  defp table_finder_options(opts) do
    Map.put(render_options(opts), :settings, given(opts, @table_settings))
  end

  defp render_options(opts) do
    opts
    |> Map.take([:width, :height, :resolution, :antialias])
    |> Map.merge(source_options(opts))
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
