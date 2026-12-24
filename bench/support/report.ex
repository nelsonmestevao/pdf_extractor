defmodule PdfExtractor.Bench.Report do
  @moduledoc """
  Writes the results of a suite to files.

  In the folder of the reports, a suite gets:

    * `<slug>.md` - the page for the documentation
    * `html/<slug>/` - the HTML report, with graphs

  All HTML reports share `html/assets`, which holds the plot library.
  """

  alias Benchee.Formatters.HTML
  alias Benchee.Formatters.Markdown
  alias Benchee.Utility.FileCreation

  @templates "bench/support/templates"
  @index "index.html"

  # A fast scenario collects up to a million samples. The statistics use all of them, but the
  # graphs look the same with fewer, and each sample adds to the size of two pages.
  @max_graph_samples 1_000

  # The documentation has its own tables, so a page inside a frame there shows only its graphs.
  @head """
  <style>
    .embedded .header, .embedded h2, .embedded table, .embedded footer { display: none; }
    .embedded article { border: none; margin: 0; padding: 0; }
  </style>
  <script>
    if (window.self !== window.top) document.documentElement.classList.add("embedded");

    // Make room for long scenario names, which the graphs cut off by default.
    window.addEventListener("load", () => {
      for (const graph of document.querySelectorAll(".js-plotly-plot")) {
        Plotly.relayout(graph, { "xaxis.automargin": true });
      }
    });
  </script>
  """

  @doc """
  Writes both reports of a suite and returns the paths a reader opens first.

  Options:

    * `:dir` - the folder of the reports
    * `:url` - where the pages of the documentation find the `html` folder
    * `:slug`, `:title` and `:description` - of the suite
    * `:facts` - when and on what the suite ran, as `{label, value}` pairs
  """
  def write(results, opts) do
    report = %{url: "#{opts[:url]}/#{opts[:slug]}", facts: opts[:facts]}
    results = put_in(results.configuration.assigns[:report], report)

    [write_markdown(results, opts), write_html(results, opts)]
  end

  @doc "The address of the graphs that compare all scenarios of an input, for the templates."
  def graphs_url(results, input) do
    "#{results.configuration.assigns.report.url}/#{FileCreation.interleave(@index, [input, "comparison"])}"
  end

  @doc """
  Repairs a table of benchee_markdown for the pages of ex_doc.

  Its width of 1% hides the table there. The comparison table does not close its header row, which
  makes the page invalid in the EPUB.
  """
  def visible_table(html) do
    html
    |> String.replace(~s(<table style="width: 1%">), "<table>")
    |> String.replace(~r{</th>\s*<tr>}, "</th>\n  </tr>\n  <tr>")
  end

  @doc """
  Lists the reports of `dir` in its `overview.md`, between the two `suites` markers.
  """
  def update_overview(dir) do
    overview = Path.join(dir, "overview.md")

    list =
      (Path.wildcard(Path.join(dir, "*.md")) -- [overview])
      |> Enum.sort()
      |> Enum.map_join("\n", &overview_entry/1)

    updated =
      Regex.replace(
        ~r/(<!-- suites:start.*?-->\n).*(<!-- suites:end -->)/s,
        File.read!(overview),
        fn _match, opening, closing -> "#{opening}\n#{list}\n\n#{closing}" end
      )

    File.write!(overview, updated)
    overview
  end

  defp overview_entry(path) do
    ["# " <> title, description | _rest] = path |> File.read!() |> String.split("\n\n", parts: 3)

    [first_sentence | _rest] =
      description |> String.replace("\n", " ") |> String.split(~r/(?<=[.:])\s/, parts: 2)

    "- [#{title}](#{Path.basename(path)}): #{first_sentence}"
  end

  defp write_markdown(results, opts) do
    path = Path.join(opts[:dir], "#{opts[:slug]}.md")

    Benchee.Formatter.output(results, Markdown, %{
      file: path,
      title: opts[:title],
      description: opts[:description],
      templates: %{main: "#{@templates}/main.eex", input: "#{@templates}/input.eex"}
    })

    path
  end

  # `HTML.write/2` prints a line per file and puts a copy of the plot library next to every
  # report, so this writes the pages itself.
  defp write_html(results, opts) do
    html_dir = Path.join(opts[:dir], "html")
    suite_dir = Path.join(html_dir, opts[:slug])
    index = Path.join(suite_dir, @index)

    # Pages of scenarios that no longer exist must not stay behind.
    File.rm_rf!(suite_dir)
    File.mkdir_p!(suite_dir)
    File.cp_r!(Application.app_dir(:benchee_html, "priv/assets"), Path.join(html_dir, "assets"))

    for {name, page} <- results |> shrink() |> HTML.format(%{file: index}) do
      page =
        page
        |> String.replace(~s("assets/), ~s("../assets/))
        |> String.replace(
          "<title>Benchee Report</title>",
          "<title>#{escape(opts[:title])}</title>"
        )
        |> String.replace("</head>", @head <> "</head>")
        |> String.replace("<footer>", "<footer>\n#{footer(opts[:facts])}")

      index |> FileCreation.interleave(name) |> File.write!(page)
    end

    index
  end

  defp shrink(results) do
    update_in(results.scenarios, fn scenarios ->
      Enum.map(scenarios, fn %{run_time_data: %{samples: samples}} = scenario ->
        samples = Enum.take_every(samples, ceil(length(samples) / @max_graph_samples))

        # The pages carry the list of outliers but never use it.
        scenario = put_in(scenario.run_time_data.statistics.outliers, [])
        put_in(scenario.run_time_data.samples, samples)
      end)
    end)
  end

  defp footer(facts) do
    facts = Enum.map_join(facts, "<br>\n", fn {label, value} -> escape("#{label}: #{value}") end)

    """
    <p>#{facts}</p>
    <p>
      The graphs draw at most #{@max_graph_samples} samples per scenario, evenly spread over the run.
      The table uses all of them.
    </p>
    """
  end

  defp escape(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
  end
end
