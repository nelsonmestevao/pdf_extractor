# Benchmarks

These pages show how long the calls of `PdfExtractor` take, and what makes them faster or slower.
Each suite compares choices you make as a user of the library, such as which function to call or
which options to pass.

## Findings

<!-- findings: write this section by hand after a full run. The runner never changes it. -->

_No findings yet. They come after the first full run._

## Suites

<!-- suites:start (`mix bench` writes this list, do not edit it by hand) -->

<!-- suites:end -->

## What is measured

Every scenario calls the library the way an application does and waits for the result. The time
covers the whole trip: the message to the `PdfExtractor` process, the work in Python, and turning
the result into Elixir data. Files are read and servers are started before the clock starts, unless
a suite says otherwise.

[Benchee](https://hexdocs.pm/benchee) runs each scenario for 2 seconds to warm up, then for 5
seconds to measure. A suite with slow calls can use other times. Each report ends with the times it
used, the date, the commit, the machine, how busy it was, and the versions of Elixir, Python and
pdfplumber.

## How to read the numbers

- **IPS** is how many times per second the call can run, one after the other. Higher is better.
- **Average** is the mean time of a call. Lower is better.
- **Deviation** is how much the times vary, as a percentage of the average. When it is high, trust
  the median more than the average.
- **Median** is the middle value: half of the calls were faster. A few slow calls do not move it.
- **99th %** is the time that 99 of 100 calls stay under. It shows the slow cases.
- **Slower** compares a scenario with the fastest one for the same input.

Compare scenarios with each other, not with your own machine. The ratios should hold on other
computers. The times will not.

In the graphs, the black lines on the bars show the deviation. The box plots show the spread: the
box holds the middle half of the calls, the line inside it is the median, and the dots are the calls
that took unusually long.

## Limits

- **Memory is not measured.** The work happens in Python, outside the memory that Erlang manages, so
  Benchee cannot see it.
- **The machine adds noise.** Other programs, power saving and heat all change the times. Treat a
  difference of a few percent as no difference. The end of each report gives the load of the machine:
  how many processes ran or waited for a core. When it is above half the number of cores, other work
  probably made the times longer.
- **Few documents.** The suites use the PDFs in `priv/fixtures`. Yours may have more pages, more
  fonts or larger images.
- **One call at a time.** Unless a suite says otherwise, nothing else uses the server during a
  measurement. In an application, calls to the same server wait for each other.

## How to run them

From a checkout of the repository:

```bash
mix bench                      # every suite, writes the reports in guides/benchmarks
mix bench --only text,tables   # some suites, by the name of their file in bench/suites
mix bench --quick              # short runs, to check that the suites work
```

A full run takes several minutes per suite. Close other programs first. A quick run writes its
reports to `tmp/bench`, because its numbers are too rough to publish.

To see the reports as part of the documentation, run `mix docs` and open `doc/index.html`.

To add a suite, create `bench/suites/<name>.exs` with a module that implements
`PdfExtractor.Bench.Suite`. The next full run adds its report to the list above.
