# Runs the benchmark suites in bench/suites.
#
#     mix bench                   # every suite
#     mix bench --only text       # some suites, by slug, separated by commas
#     mix bench --quick           # short runs, to check that the suites work

{opts, _rest} = OptionParser.parse!(System.argv(), strict: [only: :string, quick: :boolean])

suites =
  case opts[:only] do
    nil -> "bench/suites/*.exs" |> Path.wildcard() |> Enum.sort()
    slugs -> slugs |> String.split(",", trim: true) |> Enum.map(&"bench/suites/#{&1}.exs")
  end

times = if opts[:quick], do: [warmup: 0.1, time: 0.5], else: [warmup: 2, time: 5]

{:ok, _pid} = PdfExtractor.start_link()

for file <- suites do
  [{suite, _bytecode} | _rest] = Code.require_file(file)

  if function_exported?(suite, :setup, 0), do: suite.setup()

  suite_opts = if function_exported?(suite, :options, 0) and !opts[:quick], do: suite.options(), else: []

  IO.puts("\n== #{suite.title()} ==\n")

  Benchee.run(suite.jobs(), Keyword.merge([inputs: suite.inputs()] ++ times, suite_opts))

  if function_exported?(suite, :teardown, 0), do: suite.teardown()
end
