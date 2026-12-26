# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

- Add the `:explicit` table strategy to `extract_tables/3` and `extract_tables_from_binary/3`, with `:explicit_vertical_lines` and `:explicit_horizontal_lines` to give the lines of a table yourself.
- Add the options that tune how tables are found: `:snap_tolerance`, `:join_tolerance` and `:intersection_tolerance` with their `_x_` and `_y_` forms, `:edge_min_length`, `:edge_min_length_prefilter`, `:min_words_vertical`, `:min_words_horizontal`, `:text_x_tolerance` and `:text_y_tolerance`.
- Add `cells: true` option to `extract_tables/3` and `extract_tables_from_binary/3` to get the box of each cell, which can be used as an area.
- Add `search/4` and `search_from_binary/4` to find text, as plain text or as a regular expression, and get the box around each match.
- Add `extract_text_lines/3` and `extract_text_lines_from_binary/3` to get every line of text with its box.
- Add `extract_hyperlinks/3` and `extract_hyperlinks_from_binary/3` to get the links of a page with their addresses and boxes.
- Add `extract_annotations/3` and `extract_annotations_from_binary/3` to get every annotation of a page, such as notes and highlights, with its kind, title, contents and box.
- Add the options that set how characters become words to `extract_text/3`, `extract_words/3`, `search/4`, `extract_text_lines/3` and their `_from_binary` versions: `:x_tolerance`, `:y_tolerance`, `:x_tolerance_ratio`, `:y_tolerance_ratio`, `:keep_blank_chars`, `:split_at_punctuation`, `:expand_ligatures`, `:use_text_flow`, `:line_dir`, `:char_dir`, `:line_dir_rotated` and `:char_dir_rotated`.
- Add the options that set how text is laid out to `extract_text/3`, `search/4` and `extract_text_lines/3`: `:x_density`, `:y_density`, `:x_shift`, `:y_shift`, `:layout_width`, `:layout_height`, `:layout_width_chars`, `:layout_height_chars`, `:line_dir_render` and `:char_dir_render`. `search/4` now takes `:layout` too.
- Add the same options to `extract_tables/3` under a `text_` prefix, such as `:text_keep_blank_chars` and `:text_layout`.
- Add `color: true` option to `extract_words/3` and `extract_words_from_binary/3` to get the fill and stroke color of each word, and `direction: true` to get whether it is upright and the way it reads.
- Add `extract_chars/3` and `extract_chars_from_binary/3` to get every character of a page with its box, font, colors and marked content tag.
- Add `extract_images/3` and `extract_images_from_binary/3` to list the images of a page with their boxes, pixel sizes and color spaces.
- Add `extract_shapes/3` and `extract_shapes_from_binary/3` to get the lines, rectangles and curves drawn on a page.
- Add `:area_mode` option to the functions that take areas, apart from `render_pages/3`. `:crop` also keeps what the edge of an area cuts through, and `:outside` keeps what lies outside the area. The default, `:within`, works as before.
- Add `extract_text_boxes/3` and `extract_text_boxes_from_binary/3` to get the blocks of text of a page, such as paragraphs and columns, in reading order.
- Add `:dedupe_chars` and `:dedupe_tolerance` options to drop characters that are drawn twice on top of each other, and `:unicode_norm` to rewrite characters in a Unicode normal form.
- Add `:repair`, `:repair_setting` and `:gs_path` options to all functions, to read a copy of the PDF that Ghostscript repairs first.
- Add `strict: true` option to `extract_metadata/2` and `extract_metadata_from_binary/2` to get an error for metadata that cannot be read.
- Fix `extract_metadata/2` returning a Python object for a metadata value that cannot be read. The value is now `nil`.
- Add `:height` option to `render_pages/3` and `render_pages_from_binary/3` to set the height of the image in pixels.
- Add `render_table_finder/3` and `render_table_finder_from_binary/3` to draw a page with the edges, crossings and cells that the table finder sees.
- Add `extract_structure_tree/3` and `extract_structure_tree_from_binary/3` to read the headings, paragraphs, figures and other elements of a tagged PDF.
- Add `:mcid` and `:tag` to the images and shapes that `extract_images/3` and `extract_shapes/3` return, to match them with the elements of the structure tree.

## [0.12.0] - 2026-12-28

- Upgrade to Python 3.15, pdfplumber 0.11.11, uv 0.14.0 and Pythonx 0.4.12.
- Update the development tools and test on Elixir 1.20.5 with Erlang/OTP 29.
- Drop the Intel Mac Nix development shell. Apple Silicon and x86_64 Linux remain supported.
- Fix words split by an ActualText that covers several glyphs, such as `offi  ce` for `office`, and read an ActualText around nested marked content
- An area that cuts through the characters of an ActualText now returns none of its text. Before, it returned all of it when the first character was inside the area
- Ignore an ActualText that is not a string, such as `null`, instead of returning an error
- Stop old copies of PDFs given as binaries from piling up in Python between calls, and free the parsed objects of each page once it is read, so files with many pages need less memory
- Run Credo, Dialyzer, the docs build, the unused dependency check and the Hex package build in CI.
- Show the changelog entries of each version in its GitHub release.
- Fix `render_pages/3` and `render_pages_from_binary/3` ignoring the exact `:width`: pages with a CropBox came out at the wrong width, and some widths came out one pixel off
- Fix rendering from several servers or processes at once, which failed with a false `Data format error` left rendering broken until the application restarted, and could crash the Erlang VM. Renders now run one at a time across all servers
- **Breaking:** An empty map of areas, `%{}`, returns `{:ok, %{}}` instead of every page. Pass `[]` to get every page.
- Add the `left`, `top`, `right` and `bottom` edges of the page to `extract_page_info/3` and `extract_page_info_from_binary/3`. Areas use these edges, which do not start at `0, 0` on every page, so the area of a whole page is `{left, top, right, bottom}` and not `{0, 0, width, height}`.
- **Breaking:** An area that crosses the edge of the page works instead of returning an error, so the box of a table or word that crosses the edge can be used as an area. Images are cut to the page. Text, words and tables include everything inside the area, even what is drawn off the page. An area fully outside the page still returns an error.
- **Breaking:** return an error for images of more than 50 million pixels and for Flate, LZW and RunLength streams that unpack to more than 100 MB, which could use up the memory and kill the whole node. Change the limits with `config :pdf_extractor, max_pixels: ..., max_stream_bytes: ...`
- Return an error for PDF streams that declare rows of more than a million values, which could also use up the memory
- Return `{:error, exception}` when the call to Python exits, for example because other Python code in the same VM kept it waiting. Before, the server crashed and every waiting caller exited with it.
- Skip requests that are still in the queue when their `:timeout` runs out or their caller dies. Before, the server did the work for callers that were already gone, which made later calls time out too.
- **Breaking:** Nodes that call a server on another node need the same version of this library as that node. A server still answers nodes that run 0.11.0, but a call from this version crashes a server that runs 0.11.0. Upgrade the nodes that run the server first.
- Keep the PDF password out of exit reasons, crash logs and errors. Errors about unknown options now name only the keys, not their values.
- Make `extract_words/3` faster, and `extract_tables/3` for tables with many cells, by bringing the words or tables of a page back from Python as one value. The `_from_binary` versions gain the same, and the results do not change.
- **Breaking:** Use the `:name` of a server as its child id, so servers with different names can run under one supervisor. Code that passes `PdfExtractor` to functions such as `Supervisor.terminate_child/2` for a server with a custom name must pass that name instead. The id of a server without a name is still `PdfExtractor`.
- Add public types and specs to `PdfExtractor`, so Dialyzer can check calls to it. Areas accept floats, such as the edges of a table.
- Rewrite the README and the function docs, and add guides for getting started, pages and areas, text and words, tables, rendering, errors and timeouts, and deployment.
- Add benchmarks, run with `mix bench`, and publish their reports in the documentation.

## [0.11.0] - 2026-10-18

- Read the text of characters a PDF gives only as ActualText, such as glyphs mapped to no text of their own, which came out as `\u0000` or not at all

## [0.10.0] - 2026-10-17

- **Breaking:** `extract_tables/3` and `extract_tables_from_binary/3` return each table as a map with its `rows` and the `left`, `right`, `top` and `bottom` edges of its bounding box, instead of only the rows
- Add `extract_page_info/3` and `extract_page_info_from_binary/3` to get the number of pages and the size and rotation of each one
- Add `font: true` option to `extract_words/3` and `extract_words_from_binary/3` to get the font name and size of each word
- Add `render_pages/3` and `render_pages_from_binary/3` to render pages or areas to PNG images

## [0.9.0] - 2026-10-17

- Add `extract_words/3` and `extract_words_from_binary/3` to get every word with its bounding box on the page
- Add `layout: true` option to `extract_text/3` and `extract_text_from_binary/3` to keep the position of the text on the page
- Add `extract_tables/3` and `extract_tables_from_binary/3` with `vertical_strategy` and `horizontal_strategy` options
- Add `password` option to every function to open encrypted PDFs

## [0.8.0] - 2026-10-16

- Upgrade Python to v3.14 and pin uv to v0.12.24 so recent CPython builds are available
- Upgrade pdfplumber to v0.11.10 (bundles pdfminer.six 20260107)
- Upgrade pythonx to v0.4.10
- Upgrade dev tooling: credo v1.7.19, dialyxir v1.4.8, ex_doc v0.40.4, styler v1.12.2

## [0.7.0] - 2026-09-27

- Fix out-of-range page numbers shifting the extracted text onto the wrong pages
- Return `{:error, exception}` for invalid arguments instead of crashing the server

## [0.6.0] - 2026-04-03

- Add configurable `timeout` option to all extraction functions (default: 5000ms)
- Add `name` option to target a specific server process

## [0.5.1] - 2026-04-03

- Upgrade pdfplumber to v0.11.9
- Upgrade pythonx to v0.4.9

## [0.5.0] - 2025-08-23

- Simplify arguments to avoid repetition
- Upgrade Python to v3.12 and pdfplumber to v0.11.7
- Lower Elixir requirement to v1.15

## [0.4.1] - 2025-07-30

- Fix `PdfExtractor.start_link/1` call to link the process correctly to the supervisor tree

## [0.4.0] - 2025-07-21

### Changed
- Made PdfExtractor a single process to avoid issues with the Python GIL

## [0.3.0] - 2025-07-20

### Added
- **Multiple Areas Support**: Extract text from multiple bounding box areas on the same page
- **Metadata Extraction**: New `extract_metadata/1` and `extract_metadata_from_binary/1` functions
- **Binary PDF Processing**: Extract text and metadata directly from PDF binary data
- **Enhanced Documentation**: Comprehensive doctests and improved API documentation
- **Improved Test Coverage**: Added extensive test suite for new functionality

### Changed
- Enhanced area-based extraction to support lists of areas per page
- Improved error handling and edge case management
- Updated type specifications for better developer experience

### Fixed
- Better handling of invalid page numbers and area coordinates
- Improved Python environment initialization

## [0.2.1] - 2025-06-27

### Fixed
- Added automatic Python dependencies download and installation
- Improved application startup process

## [0.2.0] - 2025-06-22

### Added
- Project badges and improved README documentation
- Enhanced configuration and documentation setup

### Changed

- Improved function naming and API consistency
- Better documentation structure

## [0.1.0] - 2025-06-21

### Added
- Initial release of PdfExtractor
- Support for extracting text from PDF files using Python's pdfplumber
- Single page text extraction
- Multi-page text extraction
- Basic area-based text extraction with bounding boxes
- Initial test suite
- Basic documentation and examples

### Dependencies
- pythonx ~> 0.4.0 for Python integration
- Requires Python with pdfplumber package installed

[Unreleased]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.12.0...HEAD
[0.12.0]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.11.0...v0.12.0
[0.11.0]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.10.0...v0.11.0
[0.10.0]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.9.0...v0.10.0
[0.9.0]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.5.1...v0.6.0
[0.5.1]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.5.0...v0.5.1
[0.5.0]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.4.1...v0.5.0
[0.4.1]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.2.1...v0.3.0
[0.2.1]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/nelsonmestevao/pdf_extractor/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/nelsonmestevao/pdf_extractor/releases/tag/v0.1.0
