defmodule PdfExtractor.PdfPlumber do
  @moduledoc false

  alias PdfExtractor.PythonTerm

  # Shared by every Python snippet. Pythonx hands binaries to Python as bytes,
  # so the password is decoded before reaching pdfplumber, which expects a str.
  #
  # Some PDFs draw characters with glyphs that map to no text and give their
  # text only as the ActualText of the marked content around them, which
  # pdfplumber ignores. Every page is laid out by pdfplumber's
  # PDFPageAggregatorWithMarkedContent, so a subclass takes its place. It
  # keeps one character per span, with the ActualText and a box around all the
  # characters of the span on that line, and the space after it if the span
  # ends in one. Spans can be nested: the outer ActualText wins. The
  # interpreter outlives each snippet: the subclass is installed only once.
  #
  # The globals of a snippet live on after it ends, until Python looks for
  # reference cycles. Snippets pop the PDF binary from them, and open_pdf closes
  # the stream that holds it, so old PDFs do not pile up there. The server process
  # still refers to the last ones until the BEAM collects its garbage.
  #
  # PDFium, which draws the images, is not thread-safe, and Pythonx runs each
  # calling process in its own thread. One lock for the whole interpreter makes
  # renders take turns. It lives in the pdfplumber module because each snippet
  # has its own globals.
  #
  # Python shares the memory of the BEAM, so a PDF that needs too much of it
  # gets the whole node killed. The limits stop the work before that: one on the
  # pixels pdfium draws, one on the bytes a stream unpacks to. pdfminer retries
  # with no limit after a zlib.error, so going over must raise something else.
  # Other Python code in the same VM that uses these packages gets the limits too.
  @python_prelude """
  import pdfplumber
  import logging
  import math
  import pypdfium2
  import re
  import threading
  import traceback
  import types
  import warnings
  import zlib
  from contextlib import contextmanager
  from io import BytesIO
  from pdfminer import pdftypes
  from pdfminer.lzw import LZWDecoder
  from pdfminer.utils import decode_text
  from pdfplumber import page as pdfplumber_page
  from pdfplumber.table import TableFinder, TableSettings
  from pdfplumber.utils import get_bbox_overlap
  from pdfplumber.utils.exceptions import PdfminerException

  logging.getLogger("pdfminer").setLevel(logging.ERROR)

  if not hasattr(pdfplumber_page, "ActualTextAggregator"):
      class ActualTextAggregator(pdfplumber_page.PDFPageAggregatorWithMarkedContent):
          def __init__(self, *args, **kwargs):
              super().__init__(*args, **kwargs)
              self.spans = []

          def begin_tag(self, tag, props=None):
              super().begin_tag(tag, props)
              span = self.spans[-1] if self.spans else None
              text = props.get("ActualText") if isinstance(props, dict) else None
              if span is None and isinstance(text, bytes):
                  span = {"text": decode_text(text), "char": None, "blank": None}
              self.spans.append(span)

          def end_tag(self):
              super().end_tag()
              span = self.spans.pop() if self.spans else None
              closed = span is not None and span not in self.spans
              if closed and span["blank"] is not None:
                  # A space after the word is not part of it, but ends it.
                  span["char"]._text = span["text"].rstrip() or span["text"]
                  self.cur_item._objs.append(span["blank"])

          def render_char(self, *args, **kwargs):
              advance = super().render_char(*args, **kwargs)
              span = self.spans[-1] if self.spans else None
              if span is None:
                  return advance
              char = self.cur_item._objs[-1]
              if span["char"] is None and span["text"]:
                  char._text = span["text"]
                  span["char"] = char
              else:
                  self.cur_item._objs.pop()
                  if span["char"] is not None:
                      span["blank"] = char if char._text.isspace() else None
                      if span["blank"] is None:
                          self.widen(span["char"], char)
              return advance

          def widen(self, first, char):
              # Only along the line: a span can go on in the next line. The boxes
              # of close lines overlap a little, those of one line by over half.
              x0, y0, x1, y1 = first.bbox
              if first.upright:
                  overlap = min(y1, char.y1) - max(y0, char.y0)
                  if overlap > min(first.height, char.height) / 2:
                      first.set_bbox((min(x0, char.x0), y0, max(x1, char.x1), y1))
              else:
                  overlap = min(x1, char.x1) - max(x0, char.x0)
                  if overlap > min(first.width, char.width) / 2:
                      first.set_bbox((x0, min(y0, char.y0), x1, max(y1, char.y1)))

      pdfplumber_page.ActualTextAggregator = ActualTextAggregator
      pdfplumber_page.PDFPageAggregatorWithMarkedContent = ActualTextAggregator
      # The text of annotations is decoded here, not by pdfplumber.
      warnings.filterwarnings("ignore", message="Could not decode", module="pdfplumber")

  render_lock = vars(pdfplumber_page).setdefault("render_lock", threading.Lock())

  if not hasattr(pdftypes, "limits"):
      def check_stream_size(output):
          limit = pdftypes.limits["max_stream_bytes"]
          if len(output) > limit:
              raise ValueError(f"unpacked stream is over the limit of {limit} bytes (max_stream_bytes)")

      def join_chunks(chunks):
          output = bytearray()
          for chunk in chunks:
              output += chunk
              check_stream_size(output)
          return bytes(output)

      def zlib_decompress(data):
          stream = zlib.decompressobj()
          # One byte more than the limit is enough to know that it is over.
          output = stream.decompress(data, pdftypes.limits["max_stream_bytes"] + 1)
          check_stream_size(output)
          if not stream.eof:
              raise zlib.error("incomplete stream")
          return output

      def run_length_chunks(data):
          position = 0
          while position < len(data) and data[position] != 128:
              length = data[position]
              if length < 128:
                  yield data[position + 1:position + 2 + length]
                  position += 2 + length
              else:
                  yield data[position + 1:position + 2] * (257 - length)
                  position += 2

      # The largest scans are far narrower than this.
      max_row_values = 1_000_000

      def check_row(values):
          if isinstance(values, int) and values > max_row_values:
              raise ValueError(f"row of {values} values is over the limit of {max_row_values}")

      def limited_png_predictor(pred, colors, columns, *args):
          # The decoder reserves a row of `columns` even when `colors` is 0.
          check_row(max(columns, colors * columns))
          return png_predictor(pred, colors, columns, *args)

      def limited_ccittfaxdecode(data, params):
          check_row(params.get("Columns"))
          return ccittfaxdecode(data, params)

      def decode(self):
          try:
              pdfminer_decode(self)
          except Exception as error:
              # Callers may keep the error, and its frames hold the unpacked data.
              traceback.clear_frames(error.__traceback__)
              raise

      def render(self, scale=1, *args, **kwargs):
          limit = pdftypes.limits["max_pixels"]
          width, height = (math.ceil(size * scale) for size in self.get_size())
          if width * height > limit:
              raise ValueError(f"image of {width} x {height} pixels is over the limit of {limit} (max_pixels)")
          return pdfium_render(self, scale, *args, **kwargs)

      pdfium_render = pypdfium2.PdfPage.render
      pypdfium2.PdfPage.render = render
      pdftypes.zlib = types.SimpleNamespace(
          decompress=zlib_decompress, decompressobj=zlib.decompressobj, error=zlib.error
      )
      png_predictor = pdftypes.apply_png_predictor
      pdftypes.apply_png_predictor = limited_png_predictor
      ccittfaxdecode = pdftypes.ccittfaxdecode
      pdftypes.ccittfaxdecode = limited_ccittfaxdecode
      pdfminer_decode = pdftypes.PDFStream.decode
      pdftypes.PDFStream.decode = decode
      pdftypes.lzwdecode = lambda data: join_chunks(LZWDecoder(BytesIO(data)).run())
      pdftypes.rldecode = lambda data: join_chunks(run_length_chunks(data))

  def keywords(settings):
      # The strings of Elixir arrive as bytes.
      return {
          key: value.decode("utf-8") if isinstance(value, bytes) else value
          for key, value in settings.items()
      }

  @contextmanager
  def open_pdf(content, options):
      pdftypes.limits = options["limits"]
      settings = keywords(options.get("open") or {})
      try:
          with open_with_password(content, options.get("password"), settings) as pdf:
              yield pdf
      finally:
          # pdfplumber leaves streams it did not open to the caller.
          if isinstance(content, BytesIO):
              content.close()

  def open_with_password(content, password, settings):
      if password is None:
          return pdfplumber.open(content, **settings)
      # A Unicode error prints the text it failed on, which here is the password.
      try:
          password = password.decode("utf-8")
          return pdfplumber.open(content, password=password, **settings)
      except (UnicodeError, PdfminerException) as error:
          cause = error.args[0] if isinstance(error, PdfminerException) else error
          if isinstance(cause, UnicodeError) and cause.object == password:
              raise ValueError("the password has characters that this PDF cannot use") from None
          raise

  """

  @python_extract_code """
  def extract_text(page, options):
      return page.extract_text(**keywords(options["text"]))

  def extract_words(page, options):
      settings = keywords(options["words"])
      font, color, direction = options["font"], options.get("color"), options.get("direction")
      if color or direction:
          attrs = ["fontname", "size"] * font + ["non_stroking_color", "stroking_color"] * bool(color)
          return encode_term([
              word_with(word, font, color, direction)
              for word in page.extract_words(extra_attrs=attrs, **settings)
          ])
      if font:
          return encode_term([
              (word["text"], float(word["x0"]), float(word["x1"]), float(word["top"]), float(word["bottom"]), font_name(word["fontname"]), float(word["size"]))
              for word in page.extract_words(extra_attrs=["fontname", "size"], **settings)
          ])
      return encode_term([
          (word["text"], float(word["x0"]), float(word["x1"]), float(word["top"]), float(word["bottom"]))
          for word in page.extract_words(**settings)
      ])

  def word_with(word, font, color, direction):
      values = [word["text"], float(word["x0"]), float(word["x1"]), float(word["top"]), float(word["bottom"])]
      if font:
          values += [font_name(word["fontname"]), float(word["size"])]
      if color:
          values += [color_values(word["non_stroking_color"]), color_values(word["stroking_color"])]
      if direction:
          values += [bool(word["upright"]), word["direction"]]
      return tuple(values)

  def color_values(color):
      # Gray, RGB or CMYK. A pattern, for one, has no list of numbers.
      if type(color) in (int, float):
          return [float(color)]
      if isinstance(color, (tuple, list)) and color and all(type(part) in (int, float) for part in color):
          return [float(part) for part in color]
      return None

  def edges(item):
      return (float(item["x0"]), float(item["top"]), float(item["x1"]), float(item["bottom"]))

  def whole(value):
      return value if type(value) is int else None

  def string(value):
      return value if isinstance(value, str) else None

  def literal_name(literal):
      # The name of a PDF name object. One that is not UTF-8 stays as bytes.
      name = getattr(literal, "name", None)
      return name.decode("latin-1") if isinstance(name, bytes) else string(name)

  def extract_chars(page, options):
      return encode_term([
          (
              char["text"], *edges(char), font_name(char["fontname"]), float(char["size"]), bool(char["upright"]),
              color_values(char["non_stroking_color"]), color_values(char["stroking_color"]),
              whole(char.get("mcid")), string(char.get("tag")),
          )
          for char in page.chars
      ])

  def extract_text_boxes(page, options):
      # pdfminer builds these when the PDF is opened with layout settings.
      return encode_term([
          (text_box["text"].rstrip("\\n"), *edges(text_box), kind == "textboxvertical")
          for kind in ("textboxhorizontal", "textboxvertical")
          for text_box in page.objects.get(kind, [])
      ])

  def extract_images(page, options):
      return encode_term([image_values(image) for image in page.images])

  # The short names that an image inside the page content can use.
  INLINE_COLOR_SPACES = {"G": "DeviceGray", "RGB": "DeviceRGB", "CMYK": "DeviceCMYK", "I": "Indexed"}

  def image_values(image):
      size = image.get("srcsize")
      width, height = size if isinstance(size, (tuple, list)) and len(size) == 2 else (None, None)
      # A name, or a list that starts with one. Either can be behind a reference.
      space = pdftypes.resolve1(image.get("colorspace"))
      for _ in range(2):
          if isinstance(space, list):
              space = pdftypes.resolve1(space[0]) if space else None
      space = literal_name(space)
      # pdfminer names an image inside the page content after its place in memory.
      inline = getattr(image.get("stream"), "objid", None) is None
      return (
          None if inline else string(image.get("name")), *edges(image),
          whole(pdftypes.resolve1(width)), whole(pdftypes.resolve1(height)), whole(pdftypes.resolve1(image.get("bits"))),
          INLINE_COLOR_SPACES.get(space, space) if inline else space, bool(image.get("imagemask")),
          whole(image.get("mcid")), string(image.get("tag")),
      )

  def extract_shapes(page, options):
      return encode_term([
          (
              kind, *edges(shape), float(shape.get("linewidth") or 0), bool(shape.get("stroke")), bool(shape.get("fill")),
              color_values(shape.get("stroking_color")), color_values(shape.get("non_stroking_color")),
              [(float(x), float(y)) for x, y in shape.get("pts") or []],
              whole(shape.get("mcid")), string(shape.get("tag")),
          )
          for kind in ("line", "rect", "curve")
          for shape in page.objects.get(kind, [])
      ])

  def search(page, options):
      matches = page.search(
          options["pattern"].decode("utf-8"),
          regex=options["regex"],
          case=options["case_sensitive"],
          main_group=options["main_group"],
          return_chars=False,
          **keywords(options["text"]),
      )
      return encode_term([
          (match["text"], *box((match["x0"], match["top"], match["x1"], match["bottom"])), list(match["groups"]))
          for match in matches
      ])

  def extract_text_lines(page, options):
      lines = page.extract_text_lines(strip=options["strip"], return_chars=False, **keywords(options["text"]))
      return encode_term([
          (line["text"], *box((line["x0"], line["top"], line["x1"], line["bottom"])))
          for line in lines
      ])

  def text_string(value):
      # PDF text is UTF-16 with a mark at the start, or else PDFDocEncoding. Many
      # writers use UTF-8 anyway, which pdfplumber reads, but it takes
      # PDFDocEncoding for UTF-16 and returns the wrong characters.
      if not isinstance(value, bytes):
          return value if isinstance(value, str) else None
      if value.startswith((b"\\xfe\\xff", b"\\xff\\xfe")):
          return value.decode("utf-16", "replace")
      try:
          return value.decode("utf-8-sig")
      except UnicodeDecodeError:
          return decode_text(value)

  def annotation(annot):
      data = annot["data"]
      action = data.get("A")
      return (
          literal_name(data.get("Subtype")),
          text_string(action.get("URI")) if isinstance(action, dict) else None,
          text_string(data.get("T")),
          text_string(data.get("Contents")),
          *box((annot["x0"], annot["top"], annot["x1"], annot["bottom"])),
      )

  def page_annotations(page):
      # pdfplumber fails on text that is neither UTF-8 nor UTF-16, unless told not to.
      page.pdf.raise_unicode_errors = False
      return [annotation(annot) for annot in page.annots]

  def extract_annotations(page, options):
      return encode_term(page_annotations(page))

  def extract_hyperlinks(page, options):
      return encode_term([annot for annot in page_annotations(page) if annot[1] is not None])

  def font_name(name):
      # Embedded fonts carry a subset tag, such as "ABCDEF+Helvetica-Bold".
      return re.sub(r"^[A-Z]{6}[+]", "", name)

  def box(edges):
      return tuple(float(edge) for edge in edges)

  def extract_tables(page, options):
      settings = TableSettings.resolve(keywords(options["settings"]))
      # The layout of the text is only for the cells: the words that the "text"
      # strategy lines up do not take it.
      text = {**settings.text_settings, **keywords(options["cell_text"])}
      tables = page.find_tables(settings)
      if options["cells"]:
          return encode_term([
              (table.extract(**text), *box(table.bbox), [[cell and box(cell) for cell in row.cells] for row in table.rows])
              for table in tables
          ])
      return encode_term([(table.extract(**text), *box(table.bbox)) for table in tables])

  def extract_page_info(page, options):
      left, top, right, bottom = (float(edge) for edge in page.bbox)
      return (float(page.width), float(page.height), page.rotation, left, top, right, bottom)

  def fit_size(page, width, height):
      # Only the part of the CropBox inside the MediaBox is rendered, but
      # pdfplumber scales whole pages by the MediaBox.
      crop, media = page.cropbox, page.mediabox
      visible = (max(crop[0], media[0]), max(crop[1], media[1]), min(crop[2], media[2]), min(crop[3], media[3]))
      if page.is_original:
          page = page.within_bbox(visible, strict=False)
      page.cropbox = visible
      # The rendered page is rounded up to whole pixels. A scale just below the
      # exact one keeps float errors from adding a pixel.
      if width is not None:
          resolution = 72 * width / page.width * (1 - 1e-6)
      else:
          resolution = 72 * height / page.height * (1 - 1e-6)
      if page.bbox != visible:
          # Areas are cut from the rendered page rounding down. The rounding up
          # above makes the real scale a bit larger, so aim half a pixel past
          # the size at that scale. pdfplumber takes the scale of both
          # directions from the width of the rendered page.
          x0, top, x1, bottom = page.bbox
          visible_width = visible[2] - visible[0]
          scale = math.ceil(visible_width * resolution / 72) / visible_width
          if width is not None:
              page.bbox = (x0, top, x0 + (width + 0.5) / scale, bottom + (bottom - top) * 2e-6)
          else:
              page.bbox = (x0, top, x1 + (x1 - x0) * 2e-6, top + (height + 0.5) / scale)
      return page, resolution

  def render_page(page, options, draw=None):
      resolution = options["resolution"]
      width, height = options["width"], options.get("height")
      if width is not None or height is not None:
          page, resolution = fit_size(page, width, height)
      with render_lock:
          try:
              image = page.to_image(resolution=resolution, antialias=options["antialias"])
          except BaseException as error:
              # The traceback keeps the PDFium document open. Close it now, while
              # no other thread is in PDFium, and not when the error is freed.
              traceback.clear_frames(error.__traceback__)
              raise
      if draw is not None:
          draw(image)
      buffer = BytesIO()
      image.save(buffer, format="PNG")
      return buffer.getvalue()

  def render_table_finder(page, options):
      # Found on the page as extract_tables gets it, before the fit to a size moves its edges.
      finder = TableFinder(page, TableSettings.resolve(keywords(options["settings"])))
      return render_page(page, options, lambda image: image.debug_tablefinder(finder))

  def structure_element(element):
      return (
          string(element.get("type")), string(element.get("id")), string(element.get("title")),
          string(element.get("lang")), string(element.get("alt_text")), string(element.get("actual_text")),
          [mcid for mcid in element.get("mcids", []) if type(mcid) is int],
          [structure_element(child) for child in element.get("children", [])],
      )

  def extract_structure_tree(page, options):
      return encode_term([structure_element(element) for element in page.structure_tree])

  def select_area(page, area, mode):
      # The frame is cut to the page, but the area as given picks the content:
      # pdfplumber drops what is not fully inside, such as a letter that starts
      # before the page edge. The strict crop raises for areas outside the page.
      frame = get_bbox_overlap(area, page.bbox)
      page.within_bbox(frame or area)
      if mode == "outside":
          # What is left keeps the frame of the page.
          return page.outside_bbox(area, strict=False)
      if mode == "crop":
          selected = page.crop(area, strict=False)
      else:
          selected = page.within_bbox(area, strict=False)
      selected.bbox = frame
      return selected

  def extract_from_page(page, areas, extract, options):
      if options.get("dedupe") is not None:
          page = page.dedupe_chars(tolerance=options["dedupe"])
      mode = options.get("area_mode")
      if areas is None:
          return extract(page, options)
      elif isinstance(areas, list):
          return [extract(select_area(page, area, mode), options) for area in areas]
      else:
          return extract(select_area(page, areas, mode), options)

  def main(content, page_numbers, areas, extract, options):
      results = {}
      with open_pdf(content, options) as pdf:
          total_pages = len(pdf.pages)
          if page_numbers is None:
              page_numbers = list(range(total_pages))
          for page_number in page_numbers:
              if page_number >= 0 and page_number < total_pages:
                  page = pdf.pages[page_number]
                  results[page_number] = extract_from_page(page, areas.get(page_number), extract, options)
                  # The PDF keeps every page, and each page keeps its parsed objects.
                  page.close()
      return results
  """

  @python_extract_metadata_code """
  def main(content, options):
      with open_pdf(content, options) as pdf:
          # pdfplumber leaves a value that it cannot read as a reference into the PDF.
          return {
              key: None if isinstance(value, pdftypes.PDFObjRef) else value
              for key, value in pdf.metadata.items()
          }
  """

  def start do
    Pythonx.uv_init(
      """
      [project]
      name = "pdf_extractor"
      version = "#{to_string(version())}"
      requires-python = "==3.15.*"
      dependencies = [
        "pdfplumber==0.11.11"
      ]
      """,
      uv_version: "0.14.0"
    )
  end

  @type settings :: %{optional(atom()) => atom() | number() | boolean() | String.t() | [number()]}

  @typedoc """
  What every call can say about the document and the selection. `:open` holds the settings that
  pdfplumber opens the PDF with, `:dedupe` the tolerance for dropping doubled characters, and
  `:area_mode` how an area picks its content.
  """
  @type options :: %{
          required(:password) => String.t() | nil,
          optional(:open) => %{optional(atom()) => atom() | boolean() | String.t() | map()},
          optional(:dedupe) => number() | nil,
          optional(:area_mode) => :within | :crop | :outside,
          optional(atom()) => term()
        }
  @type word_options :: options()
  @type render_options :: options()
  @type text_options :: options()
  @type search_options :: options()
  @type text_line_options :: options()
  @type table_options :: options()

  @spec extract_text(file_path :: String.t(), PdfExtractor.pages(), text_options()) ::
          %{PdfExtractor.page() => String.t() | list(String.t())}
  def extract_text(file_path, pages, options) do
    from_file(file_path, pages, "extract_text", options)
  end

  @doc """
    This version avoids the need to put the pdf on a filesystem.
    This allows this to work
    url = "https://erlang.org/download/armstrong_thesis_2003.pdf"
    url |> :httpc.request() |> elem(1) |> elem(2) |> :binary.list_to_bin() |> PdfExtractor.extract_text_from_binary()
  """
  @spec extract_text_from_binary(binary(), PdfExtractor.pages(), text_options()) ::
          %{PdfExtractor.page() => String.t() | list(String.t())}
  def extract_text_from_binary(binary, pages, options) do
    from_binary(binary, pages, "extract_text", options)
  end

  @spec extract_words(file_path :: String.t(), PdfExtractor.pages(), word_options()) ::
          %{PdfExtractor.page() => list(PdfExtractor.word()) | list(list(PdfExtractor.word()))}
  def extract_words(file_path, pages, options) do
    file_path
    |> from_file(pages, "extract_words", options)
    |> decode_pages(word_decoder(options))
  end

  @spec extract_words_from_binary(binary(), PdfExtractor.pages(), word_options()) ::
          %{PdfExtractor.page() => list(PdfExtractor.word()) | list(list(PdfExtractor.word()))}
  def extract_words_from_binary(binary, pages, options) do
    binary
    |> from_binary(pages, "extract_words", options)
    |> decode_pages(word_decoder(options))
  end

  @spec search(file_path :: String.t(), PdfExtractor.pages(), search_options()) ::
          %{PdfExtractor.page() => list(PdfExtractor.match()) | list(list(PdfExtractor.match()))}
  def search(file_path, pages, options) do
    file_path |> from_file(pages, "search", options) |> decode_pages(&decode_match/1)
  end

  @spec search_from_binary(binary(), PdfExtractor.pages(), search_options()) ::
          %{PdfExtractor.page() => list(PdfExtractor.match()) | list(list(PdfExtractor.match()))}
  def search_from_binary(binary, pages, options) do
    binary |> from_binary(pages, "search", options) |> decode_pages(&decode_match/1)
  end

  @spec extract_text_lines(file_path :: String.t(), PdfExtractor.pages(), text_line_options()) ::
          %{
            PdfExtractor.page() => list(PdfExtractor.text_line()) | list(list(PdfExtractor.text_line()))
          }
  def extract_text_lines(file_path, pages, options) do
    file_path
    |> from_file(pages, "extract_text_lines", options)
    |> decode_pages(&decode_text_line/1)
  end

  @spec extract_text_lines_from_binary(binary(), PdfExtractor.pages(), text_line_options()) ::
          %{
            PdfExtractor.page() => list(PdfExtractor.text_line()) | list(list(PdfExtractor.text_line()))
          }
  def extract_text_lines_from_binary(binary, pages, options) do
    binary
    |> from_binary(pages, "extract_text_lines", options)
    |> decode_pages(&decode_text_line/1)
  end

  @spec extract_annotations(file_path :: String.t(), PdfExtractor.pages(), options()) ::
          %{
            PdfExtractor.page() => list(PdfExtractor.annotation()) | list(list(PdfExtractor.annotation()))
          }
  def extract_annotations(file_path, pages, options) do
    file_path
    |> from_file(pages, "extract_annotations", options)
    |> decode_pages(&decode_annotation/1)
  end

  @spec extract_annotations_from_binary(binary(), PdfExtractor.pages(), options()) ::
          %{
            PdfExtractor.page() => list(PdfExtractor.annotation()) | list(list(PdfExtractor.annotation()))
          }
  def extract_annotations_from_binary(binary, pages, options) do
    binary
    |> from_binary(pages, "extract_annotations", options)
    |> decode_pages(&decode_annotation/1)
  end

  @spec extract_hyperlinks(file_path :: String.t(), PdfExtractor.pages(), options()) ::
          %{
            PdfExtractor.page() => list(PdfExtractor.annotation()) | list(list(PdfExtractor.annotation()))
          }
  def extract_hyperlinks(file_path, pages, options) do
    file_path
    |> from_file(pages, "extract_hyperlinks", options)
    |> decode_pages(&decode_annotation/1)
  end

  @spec extract_hyperlinks_from_binary(binary(), PdfExtractor.pages(), options()) ::
          %{
            PdfExtractor.page() => list(PdfExtractor.annotation()) | list(list(PdfExtractor.annotation()))
          }
  def extract_hyperlinks_from_binary(binary, pages, options) do
    binary
    |> from_binary(pages, "extract_hyperlinks", options)
    |> decode_pages(&decode_annotation/1)
  end

  @spec extract_chars(file_path :: String.t(), PdfExtractor.pages(), options()) ::
          %{
            PdfExtractor.page() => list(PdfExtractor.character()) | list(list(PdfExtractor.character()))
          }
  def extract_chars(file_path, pages, options) do
    file_path |> from_file(pages, "extract_chars", options) |> decode_pages(&decode_char/1)
  end

  @spec extract_chars_from_binary(binary(), PdfExtractor.pages(), options()) ::
          %{
            PdfExtractor.page() => list(PdfExtractor.character()) | list(list(PdfExtractor.character()))
          }
  def extract_chars_from_binary(binary, pages, options) do
    binary |> from_binary(pages, "extract_chars", options) |> decode_pages(&decode_char/1)
  end

  @spec extract_text_boxes(file_path :: String.t(), PdfExtractor.pages(), options()) ::
          %{
            PdfExtractor.page() => list(PdfExtractor.text_box()) | list(list(PdfExtractor.text_box()))
          }
  def extract_text_boxes(file_path, pages, options) do
    file_path
    |> from_file(pages, "extract_text_boxes", options)
    |> decode_pages(&decode_text_box/1)
  end

  @spec extract_text_boxes_from_binary(binary(), PdfExtractor.pages(), options()) ::
          %{
            PdfExtractor.page() => list(PdfExtractor.text_box()) | list(list(PdfExtractor.text_box()))
          }
  def extract_text_boxes_from_binary(binary, pages, options) do
    binary
    |> from_binary(pages, "extract_text_boxes", options)
    |> decode_pages(&decode_text_box/1)
  end

  @spec extract_images(file_path :: String.t(), PdfExtractor.pages(), options()) ::
          %{PdfExtractor.page() => list(PdfExtractor.image()) | list(list(PdfExtractor.image()))}
  def extract_images(file_path, pages, options) do
    file_path |> from_file(pages, "extract_images", options) |> decode_pages(&decode_image/1)
  end

  @spec extract_images_from_binary(binary(), PdfExtractor.pages(), options()) ::
          %{PdfExtractor.page() => list(PdfExtractor.image()) | list(list(PdfExtractor.image()))}
  def extract_images_from_binary(binary, pages, options) do
    binary |> from_binary(pages, "extract_images", options) |> decode_pages(&decode_image/1)
  end

  @spec extract_shapes(file_path :: String.t(), PdfExtractor.pages(), options()) ::
          %{PdfExtractor.page() => list(PdfExtractor.shape()) | list(list(PdfExtractor.shape()))}
  def extract_shapes(file_path, pages, options) do
    file_path |> from_file(pages, "extract_shapes", options) |> decode_pages(&decode_shape/1)
  end

  @spec extract_shapes_from_binary(binary(), PdfExtractor.pages(), options()) ::
          %{PdfExtractor.page() => list(PdfExtractor.shape()) | list(list(PdfExtractor.shape()))}
  def extract_shapes_from_binary(binary, pages, options) do
    binary |> from_binary(pages, "extract_shapes", options) |> decode_pages(&decode_shape/1)
  end

  @spec extract_tables(file_path :: String.t(), PdfExtractor.pages(), table_options()) ::
          %{PdfExtractor.page() => list(PdfExtractor.table()) | list(list(PdfExtractor.table()))}
  def extract_tables(file_path, pages, options) do
    file_path |> from_file(pages, "extract_tables", options) |> decode_pages(&decode_table/1)
  end

  @spec extract_tables_from_binary(binary(), PdfExtractor.pages(), table_options()) ::
          %{PdfExtractor.page() => list(PdfExtractor.table()) | list(list(PdfExtractor.table()))}
  def extract_tables_from_binary(binary, pages, options) do
    binary |> from_binary(pages, "extract_tables", options) |> decode_pages(&decode_table/1)
  end

  @spec extract_page_info(
          file_path :: String.t(),
          PdfExtractor.page() | list(PdfExtractor.page()),
          options()
        ) ::
          %{PdfExtractor.page() => PdfExtractor.page_info()}
  def extract_page_info(file_path, pages, options) when is_integer(pages) or is_list(pages) do
    file_path
    |> from_file(pages, "extract_page_info", options)
    |> decode_pages(&decode_page_info/1)
  end

  @spec extract_page_info_from_binary(
          binary(),
          PdfExtractor.page() | list(PdfExtractor.page()),
          options()
        ) ::
          %{PdfExtractor.page() => PdfExtractor.page_info()}
  def extract_page_info_from_binary(binary, pages, options) when is_integer(pages) or is_list(pages) do
    binary
    |> from_binary(pages, "extract_page_info", options)
    |> decode_pages(&decode_page_info/1)
  end

  @spec render_pages(file_path :: String.t(), PdfExtractor.pages(), render_options()) ::
          %{PdfExtractor.page() => binary() | list(binary())}
  def render_pages(file_path, pages, options) do
    from_file(file_path, pages, "render_page", options)
  end

  @spec render_pages_from_binary(binary(), PdfExtractor.pages(), render_options()) ::
          %{PdfExtractor.page() => binary() | list(binary())}
  def render_pages_from_binary(binary, pages, options) do
    from_binary(binary, pages, "render_page", options)
  end

  @spec render_table_finder(file_path :: String.t(), PdfExtractor.pages(), render_options()) ::
          %{PdfExtractor.page() => binary() | list(binary())}
  def render_table_finder(file_path, pages, options) do
    from_file(file_path, pages, "render_table_finder", options)
  end

  @spec render_table_finder_from_binary(binary(), PdfExtractor.pages(), render_options()) ::
          %{PdfExtractor.page() => binary() | list(binary())}
  def render_table_finder_from_binary(binary, pages, options) do
    from_binary(binary, pages, "render_table_finder", options)
  end

  @spec extract_structure_tree(
          file_path :: String.t(),
          PdfExtractor.page() | [PdfExtractor.page()],
          options()
        ) :: %{PdfExtractor.page() => [PdfExtractor.structure_element()]}
  def extract_structure_tree(file_path, pages, options) when is_integer(pages) or is_list(pages) do
    file_path
    |> from_file(pages, "extract_structure_tree", options)
    |> decode_pages(&decode_structure_element/1)
  end

  @spec extract_structure_tree_from_binary(
          binary(),
          PdfExtractor.page() | [PdfExtractor.page()],
          options()
        ) :: %{PdfExtractor.page() => [PdfExtractor.structure_element()]}
  def extract_structure_tree_from_binary(binary, pages, options) when is_integer(pages) or is_list(pages) do
    binary
    |> from_binary(pages, "extract_structure_tree", options)
    |> decode_pages(&decode_structure_element/1)
  end

  # `extractor` names the Python function that reads one page or area.
  defp from_file(file_path, pages, extractor, options) do
    {page_numbers, areas} = normalize_pages(pages)
    bindings = %{"file_path" => file_path}
    extract("file_path.decode('utf-8')", bindings, page_numbers, areas, extractor, options)
  end

  defp from_binary(binary, pages, extractor, options) do
    {page_numbers, areas} = normalize_pages(pages)
    bindings = %{"binary" => binary}
    extract("BytesIO(globals().pop('binary'))", bindings, page_numbers, areas, extractor, options)
  end

  defp normalize_pages(page_number) when is_integer(page_number), do: {[page_number], %{}}
  # `nil` asks for every page. An empty map of areas asks for none.
  defp normalize_pages([]), do: {nil, %{}}
  defp normalize_pages(pages) when is_list(pages), do: {pages, %{}}
  defp normalize_pages(pages) when is_map(pages), do: {Map.keys(pages), pages}

  # `options` must use atom keys: Pythonx turns atoms into Python strings but
  # binaries into bytes, so string keys would not be readable as `options["key"]`.
  defp extract(content_expr, bindings, page_numbers, areas, extractor, options) do
    globals =
      Map.merge(bindings, %{
        "page_numbers" => page_numbers,
        "areas" => areas,
        "options" => put_limits(options)
      })

    """
    #{@python_prelude}#{PythonTerm.encoder()}
    #{@python_extract_code}

    main(#{content_expr}, page_numbers, areas, #{extractor}, options)
    """
    |> Pythonx.eval(globals)
    |> elem(0)
    |> Pythonx.decode()
  end

  # Python returns structured values as tuples. A page value is one tuple, or a list of
  # tuples encoded as one binary, or a list of such binaries when several areas were
  # requested.
  defp decode_pages(by_page, decode_one) do
    Map.new(by_page, fn {page_number, value} -> {page_number, decode_value(value, decode_one)} end)
  end

  defp decode_value(bytes, decode_one) when is_binary(bytes) do
    bytes |> PythonTerm.decode() |> decode_value(decode_one)
  end

  defp decode_value(values, decode_one) when is_list(values) do
    Enum.map(values, &decode_value(&1, decode_one))
  end

  defp decode_value(value, decode_one), do: decode_one.(value)

  # The values of a word come in this order, with the ones that were asked for.
  defp word_decoder(%{color: false, direction: false}), do: &decode_word/1

  defp word_decoder(options) do
    keys =
      [:text, :left, :right, :top, :bottom] ++
        if(options.font, do: [:font_name, :font_size], else: []) ++
        if(options.color, do: [:fill_color, :stroke_color], else: []) ++
        if(options.direction, do: [:upright, :direction], else: [])

    fn word ->
      keys
      |> Enum.zip(Tuple.to_list(word))
      |> Map.new()
      |> update_direction()
    end
  end

  defp update_direction(%{direction: direction} = word) do
    %{word | direction: String.to_existing_atom(direction)}
  end

  defp update_direction(word), do: word

  defp decode_word({text, left, right, top, bottom}) do
    %{text: text, left: left, right: right, top: top, bottom: bottom}
  end

  defp decode_word({text, left, right, top, bottom, font_name, font_size}) do
    %{
      text: text,
      left: left,
      right: right,
      top: top,
      bottom: bottom,
      font_name: font_name,
      font_size: font_size
    }
  end

  defp decode_match({text, left, top, right, bottom, groups}) do
    %{text: text, left: left, top: top, right: right, bottom: bottom, groups: groups}
  end

  defp decode_text_line({text, left, top, right, bottom}) do
    %{text: text, left: left, top: top, right: right, bottom: bottom}
  end

  defp decode_char({text, left, top, right, bottom, font_name, font_size, upright, fill_color, stroke_color, mcid, tag}) do
    %{
      text: text,
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      font_name: font_name,
      font_size: font_size,
      upright: upright,
      fill_color: fill_color,
      stroke_color: stroke_color,
      mcid: mcid,
      tag: tag
    }
  end

  defp decode_structure_element({type, id, title, lang, alt_text, actual_text, mcids, children}) do
    %{
      type: type,
      id: id,
      title: title,
      lang: lang,
      alt_text: alt_text,
      actual_text: actual_text,
      mcids: mcids,
      children: Enum.map(children, &decode_structure_element/1)
    }
  end

  defp decode_text_box({text, left, top, right, bottom, vertical}) do
    %{text: text, left: left, top: top, right: right, bottom: bottom, vertical: vertical}
  end

  defp decode_image({name, left, top, right, bottom, pixel_width, pixel_height, bits, color_space, mask, mcid, tag}) do
    %{
      mcid: mcid,
      tag: tag,
      name: name,
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      pixel_width: pixel_width,
      pixel_height: pixel_height,
      bits: bits,
      color_space: color_space,
      mask: mask
    }
  end

  @shape_types %{"line" => :line, "rect" => :rect, "curve" => :curve}

  defp decode_shape(
         {type, left, top, right, bottom, line_width, stroke, fill, stroke_color, fill_color, points, mcid, tag}
       ) do
    %{
      mcid: mcid,
      tag: tag,
      type: Map.fetch!(@shape_types, type),
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      line_width: line_width,
      stroke: stroke,
      fill: fill,
      stroke_color: stroke_color,
      fill_color: fill_color,
      points: points
    }
  end

  defp decode_annotation({subtype, uri, title, contents, left, top, right, bottom}) do
    %{
      subtype: subtype,
      uri: uri,
      title: title,
      contents: contents,
      left: left,
      top: top,
      right: right,
      bottom: bottom
    }
  end

  defp decode_table({rows, left, top, right, bottom}) do
    %{rows: rows, left: left, right: right, top: top, bottom: bottom}
  end

  defp decode_table({rows, left, top, right, bottom, cells}) do
    %{rows: rows, left: left, right: right, top: top, bottom: bottom, cells: cells}
  end

  defp decode_page_info({width, height, rotation, left, top, right, bottom}) do
    %{
      width: width,
      height: height,
      rotation: rotation,
      left: left,
      top: top,
      right: right,
      bottom: bottom
    }
  end

  @spec extract_metadata(file_path :: String.t(), options()) :: %{String.t() => term()}
  def extract_metadata(file_path, options) do
    """
    #{@python_prelude}#{@python_extract_metadata_code}

    main(file_path.decode('utf-8'), options)
    """
    |> Pythonx.eval(%{"file_path" => file_path, "options" => put_limits(options)})
    |> elem(0)
    |> Pythonx.decode()
  end

  @spec extract_metadata_from_binary(binary(), options()) :: %{String.t() => term()}
  def extract_metadata_from_binary(binary, options) do
    """
    #{@python_prelude}#{@python_extract_metadata_code}

    main(BytesIO(globals().pop('binary')), options)
    """
    |> Pythonx.eval(%{"binary" => binary, "options" => put_limits(options)})
    |> elem(0)
    |> Pythonx.decode()
  end

  defp put_limits(options) do
    limits =
      Map.new([max_pixels: 50_000_000, max_stream_bytes: 100_000_000], fn {key, default} ->
        {key, validate_limit!(key, Application.get_env(:pdf_extractor, key, default))}
      end)

    Map.put(options, :limits, limits)
  end

  defp validate_limit!(_key, limit) when is_integer(limit) and limit > 0, do: limit

  defp validate_limit!(key, limit) do
    raise ArgumentError,
          "expected #{inspect(key)} to be a positive integer, got: #{inspect(limit)}"
  end

  defp version do
    Application.spec(:pdf_extractor, :vsn)
  end
end
