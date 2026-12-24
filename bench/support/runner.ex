defmodule PdfExtractor.Bench.Runner do
  @moduledoc """
  Runs the suites in `bench/suites` and writes their reports.

      mix bench                      # every suite
      mix bench --only text,render   # some suites, by slug
      mix bench --quick              # short runs, to check that the suites work

  A full run writes its reports to `guides/benchmarks`, which is part of the documentation. The
  numbers of a quick run are too rough to publish, so its reports go to `tmp/bench`.

  A suite that fails does not stop the others, but the command then exits with an error.
  """

  alias Benchee.Conversion.Duration
  alias PdfExtractor.Bench.Environment
  alias PdfExtractor.Bench.Progress
  alias PdfExtractor.Bench.Report
  alias PdfExtractor.Bench.Suite
  alias PdfExtractor.Bench.Terminal
  alias PdfExtractor.Bench.TerminalTable

  @suites "bench/suites"

  # `url` is where the Markdown reports find the HTML ones. ex_doc copies them to `benchmarks`.
  @full %{name: "full", times: [warmup: 2, time: 5], dir: "guides/benchmarks", url: "benchmarks"}
  @quick %{
    name: "quick, too short to trust the numbers",
    times: [warmup: 0.1, time: 0.5],
    dir: "tmp/bench",
    url: "html"
  }

  def main(argv) do
    {slugs, mode} = parse!(argv)

    # Benchee runs jobs in linked processes. A job that fails must not take the runner down.
    Process.flag(:trap_exit, true)
    Terminal.setup()

    {:ok, _pid} = Supervisor.start_link([PdfExtractor], strategy: :one_for_one)

    facts = Environment.rows() ++ [{"Mode", mode.name}]

    header =
      facts ++ [{"Load", load_fact([Environment.load()])}, {"Suites", Enum.join(slugs, ", ")}]

    Terminal.box("PdfExtractor benchmarks", header, :cyan)

    results =
      for {slug, position} <- Enum.with_index(slugs, 1) do
        {slug, run(slug, "#{position}/#{length(slugs)}", mode, facts)}
      end

    written = for {_slug, {:ok, paths}} <- results, path <- paths, do: path
    failed = for {slug, :error} <- results, do: slug

    if written != [], do: Terminal.box("Reports", written ++ overview(mode), :green)

    if failed != [] do
      Terminal.box("Failed", failed, :red)
      exit({:shutdown, 1})
    end
  end

  defp parse!(argv) do
    {opts, rest} = OptionParser.parse!(argv, strict: [only: :string, quick: :boolean])

    available =
      "#{@suites}/*.exs" |> Path.wildcard() |> Enum.map(&Path.basename(&1, ".exs")) |> Enum.sort()

    slugs =
      if opts[:only],
        do: opts[:only] |> String.split(",", trim: true) |> Enum.uniq(),
        else: available

    if rest != [],
      do: abort("Unknown arguments: #{Enum.join(rest, " ")}. Select suites with --only.")

    if slugs == [] or slugs -- available != [] do
      abort("No such suite: #{Enum.join(slugs -- available, ", ")}. There is #{Enum.join(available, ", ")}.")
    end

    {slugs, if(opts[:quick], do: @quick, else: @full)}
  end

  defp abort(message) do
    IO.puts(:stderr, message)
    exit({:shutdown, 1})
  end

  defp run(slug, position, mode, facts) do
    suite = load!(slug)

    # `teardown/0` also cleans up after a `setup/0` that fails halfway. It may fail itself then, so
    # the first error is reported before it runs.
    try do
      if function_exported?(suite, :setup, 0), do: suite.setup()
      {results, measured} = measure(suite, "#{position} #{suite.title()}", mode)
      Benchee.Formatter.output(results, TerminalTable)

      paths =
        Report.write(results,
          dir: mode.dir,
          url: mode.url,
          slug: slug,
          title: suite.title(),
          description: suite.description(),
          facts: facts ++ measured
        )

      {:ok, paths}
    catch
      kind, reason -> report_failure(slug, kind, reason, __STACKTRACE__)
    after
      if function_exported?(suite, :teardown, 0), do: suite.teardown()
    end
  catch
    kind, reason -> report_failure(slug, kind, reason, __STACKTRACE__)
  end

  # A job failed in a process of its own, and Erlang has already logged why.
  defp report_failure(slug, :exit, {_reason, {Task, :await, _args}}, _stacktrace) do
    Terminal.puts(Owl.Data.tag("\n#{slug} failed. The error is above.\n", :red))
    :error
  end

  defp report_failure(slug, kind, reason, stacktrace) do
    Terminal.puts(Owl.Data.tag("\n#{slug} failed.\n#{Exception.format(kind, reason, stacktrace)}", :red))

    :error
  end

  defp load!(slug) do
    path = "#{@suites}/#{slug}.exs"
    modules = path |> Code.require_file() |> Enum.map(fn {module, _bytecode} -> module end)

    Enum.find(modules, &suite?/1) ||
      raise "#{path} has no module that implements #{inspect(Suite)}"
  end

  defp suite?(module) do
    behaviours = for {:behaviour, behaviours} <- module.module_info(:attributes), do: behaviours
    Suite in List.flatten(behaviours)
  end

  defp measure(suite, heading, mode) do
    options = if function_exported?(suite, :options, 0), do: suite.options(), else: []
    options = if mode == @quick, do: Keyword.drop(options, [:warmup, :time]), else: options

    benchmark =
      [inputs: suite.inputs()]
      |> Keyword.merge(mode.times)
      |> Keyword.merge(options)
      |> Keyword.put(:print, benchmarking: false)
      |> Benchee.init()
      |> Benchee.system()

    benchmark =
      Enum.reduce(suite.jobs(), benchmark, fn {name, job}, acc ->
        Benchee.benchmark(acc, name, job)
      end)

    load = Environment.load()
    warn_if_busy(load)
    Progress.start(heading)
    started_at = System.monotonic_time(:nanosecond)

    try do
      # A process of its own, so that every process Benchee started ends with it when a job fails.
      collect = Task.async(fn -> Benchee.Benchmark.collect(benchmark, Progress) end)
      results = Task.await(collect, :infinity)
      duration = Terminal.duration(System.monotonic_time(:nanosecond) - started_at)
      Progress.stop("#{length(results.scenarios)} scenarios in #{duration}\n")

      measured = [
        {"Run times", run_times(results.configuration, duration)},
        {"Load", load_fact([load, Environment.load()])}
      ]

      {results |> Benchee.statistics() |> Benchee.relative_statistics(), measured}
    catch
      kind, reason ->
        Progress.abort()
        :erlang.raise(kind, reason, __STACKTRACE__)
    end
  end

  # Without `/proc/loadavg` there is no load, and no warning.
  defp warn_if_busy(load) do
    if load && load > Environment.busy_load() do
      Terminal.box(
        "Warning: this machine is busy",
        [
          "The load average is #{Environment.format_load(load)} on #{System.schedulers_online()} cores.",
          "Other work will make these times longer and less steady.",
          "Run again when the load is below #{Environment.format_load(Environment.busy_load())}."
        ],
        :yellow
      )
    end
  end

  defp load_fact([nil | _rest]), do: Environment.format_load(nil)
  defp load_fact([load]), do: "#{Environment.format_load(load)} (1-minute average)"

  defp load_fact([load, load_at_end]) do
    "#{Environment.format_load(load)} at the start and #{Environment.format_load(load_at_end)} at the end (1-minute average)"
  end

  defp run_times(configuration, duration) do
    warmup = Duration.format_human(configuration.warmup)
    time = Duration.format_human(configuration.time)

    "#{warmup} of warmup and #{time} of measurement per scenario, #{duration} in total"
  end

  defp overview(@full), do: [Report.update_overview(@full.dir)]
  defp overview(@quick), do: []
end
