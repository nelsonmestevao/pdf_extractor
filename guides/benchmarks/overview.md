# Benchmarks

These pages show how long the calls of `PdfExtractor` take, and what makes them faster or slower.
Each suite compares choices you make as a user of the library, such as which function to call or
which options to pass.

## Findings

<!-- findings: write this section by hand after a full run. The runner never changes it. -->

The machine was busy during the first run. In the second run, the load ranged from 2 to 5
on 8 cores. The figures below use the medians from the second run. Most medians varied by
up to about 25% between runs. Some varied more. We count a difference only when the gap
exceeded about 25% in both runs and the same choice was faster each time.

- **[Plain text](text.md) took about 33 ms on the sparse invoice page and about 68 ms on the
  dense book page.** Turning on `layout: true` or selecting one or four areas made no
  measurable difference. pdfplumber reads and lays out the whole page before it selects an area.
- **[Words with fonts and tables with `:text`](structured.md) had the highest medians on dense
  prose.** Both took about 120 ms, or about 1.8 times as long as plain text on that page.
  Words without fonts took about 97 ms, or about 45% longer than plain text. The page had
  no table, but `:text` treated the prose as one. The default `:lines` strategy found none.
- **[Doubling the page count from 50 to 100](scaling.md) roughly doubled the time.** Text
  took about 53 to 55 ms per dense page and words took about 80 to 85 ms. At those rates,
  the default 5-second `:timeout` would fit about 92 to 94 pages of text or about 59 to 63
  pages of words. These estimates rest on very few samples. Leave room for slower pages
  and time spent waiting for the server.
- **[Ask for several pages in one call](scaling.md) on long files.** For 100 pages of text,
  one call per page took about 45% longer than one call for all pages. On the book's 10 full
  pages, we found no measurable difference.
- **[Rendering a PNG](render.md) took longer as the pixel count grew.** The book page took
  about 33 ms at 800 pixels wide and about 110 ms at 1,600. At 800 pixels wide, the small
  area took about 78 ms. The library scales the full page to give the area that width, then
  crops it. At a fixed resolution of 150 pixels per inch, the area took about half as long
  as the full page. Antialiasing made no measurable difference to the time.
- **[A file path and a binary](overhead.md) showed no measurable difference** in first-page
  text extraction, even on the 4 MB book. Each call copies the binary into Python. The test
  starts with the binary in memory.
- **[Reading metadata](overhead.md) took about 0.83 to 5.6 ms** across the files. Going
  through an idle `PdfExtractor` server added no measurable time.
- **[More callers or a pool of servers](concurrency.md) did not speed up text extraction.**
  Calling Python directly gave no measurable speedup either. All callers share one Python
  interpreter lock, so only one can run Python code at a time.
- **[Use one server for all rendering](concurrency.md) until the library locks access to
  PDFium.** PDFium is not thread-safe. In a separate test on `main`, almost every call
  failed when four servers rendered PDFs at once.

## Suites

<!-- suites:start (`mix bench` writes this list, do not edit it by hand) -->

- [Concurrent callers](concurrency.md): Shows what happens when several processes extract text at the same time.
- [Call overhead](overhead.md): Measures the fixed cost of a call, and what the way you pass the PDF adds to it.
- [Rendering](render.md): Renders one page to a PNG image with `render_pages/3`.
- [Scaling with the number of pages](scaling.md): Shows how the time grows with the number of pages, and whether to ask for many pages in one call or for one page per call.
- [Kinds of extraction](structured.md): Compares what each kind of extraction costs on the same page:
- [Text extraction options](text.md): Shows what the options of `extract_text/3` cost.

<!-- suites:end -->

## What is measured

Each sample covers one job from start to finish. A job can make one call or a batch of calls.
Most jobs use the public API. Their times include the trip to the `PdfExtractor` server and
back, the work in Python and the time to turn the result into Elixir data. The "no server"
jobs call the library's internal module directly.

The runner starts the servers before timing any jobs. For a file path, the time includes
opening and reading the file. For a binary, the suite reads the file into memory before
the clock starts. The time to copy the binary into Python still counts.

[Benchee](https://hexdocs.pm/benchee) runs each scenario for 2 seconds to warm up, then for 5
seconds to measure. A suite with slow calls can use other times. Each report ends with the times it
used, the date, the commit, the machine, how busy it was, and the versions of Elixir, Python and
pdfplumber.

## How to read the numbers

- **IPS** is how many times per second the job can run, one run after another. Higher is better.
- **Average** is the mean time for one run of the job. Lower is better.
- **Deviation** shows how much the times vary as a percentage of the average. With only two
  or three samples, it tells you little. With one sample, it always reads 0%.
- **Median** is the middle time when you sort the samples from fastest to slowest.
- **99th %** is the 99th percentile. About 99% of runs took this long or less. With fewer
  than 100 samples, this value is at or near the slowest time.
- **Samples** counts how many times Benchee timed the job after warmup. A batch counts as
  one sample, even if it includes several calls.
- **Slower** compares a scenario with the fastest one for the same input.

Compare jobs on the same input. Both the times and the ratios can change on your machine.

In the graphs, the black lines on the bars show the deviation. In a box plot, the box holds
the middle half of the samples. The line inside it marks the median. Dots outside the
whiskers show unusually fast or slow runs.

## Limits

- **Memory is not measured.** The work happens in Python, outside the memory that Erlang manages, so
  Benchee cannot see it.
- **The machine adds noise.** Other programs, power saving and heat can change the times. For
  these runs, we treat gaps of about 25% or less as no measurable difference. Each report
  ends with the load at the start and end of the suite. A high load can make jobs take longer.
- **Few documents.** The suites use the PDFs in `priv/fixtures`. Yours may have more pages, more
  fonts or larger images.
- **One call at a time.** Unless a suite says otherwise, nothing else uses the server during a
  measurement. In an application, calls to the same server wait for each other.

## How to run them

`mix bench` needs Elixir 1.16 or newer because the benchmark runner uses Owl. Run these
commands from the root of the repository.

```bash
mix bench                      # every suite, writes the reports in guides/benchmarks
mix bench --only text,render   # some suites, by the name of their file in bench/suites
mix bench --quick              # short runs, to check that the suites work
```

Close other programs before a full run. Each report lists how long its suite took. A quick
run writes its reports to `tmp/bench` because its numbers are too rough to publish.

To see the reports as part of the documentation, run `mix docs` and open `doc/index.html`.

To add a suite, create `bench/suites/<name>.exs` with a module that implements
`PdfExtractor.Bench.Suite`. The next full run adds its report to the list above.
