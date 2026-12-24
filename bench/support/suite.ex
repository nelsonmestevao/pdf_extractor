defmodule PdfExtractor.Bench.Suite do
  @moduledoc """
  A group of related benchmark scenarios that ends up as one report.

  Each suite lives in its own file, `bench/suites/<slug>.exs`, and defines one module that
  implements this behaviour. The file name is the slug of the suite: it selects the suite on the
  command line (`mix bench --only <slug>`) and names its reports.

  The runner starts a `PdfExtractor` server under its default name before any suite runs. For each
  suite it calls `c:setup/0`, then `c:inputs/0` and `c:jobs/0`, and `c:teardown/0` at the end, even
  when `c:setup/0` or a job fails.
  """

  @typedoc "What a job receives: the value of the input it runs against."
  @type input :: term()

  @doc "The title of the report, such as `\"Text extraction\"`."
  @callback title() :: String.t()

  @doc """
  One or more Markdown paragraphs that open the report.

  Say what the suite measures, which fixtures it uses and how to read the results.
  """
  @callback description() :: String.t()

  @doc """
  The scenarios to compare, by name.

  Every job takes one argument, the value of the input it runs against.
  """
  @callback jobs() :: %{String.t() => (input() -> term())}

  @doc """
  The inputs every job runs against, as `{name, value}` pairs in the order they are reported.

  Read files and build values here so that work stays out of the measurements.
  """
  @callback inputs() :: [{String.t(), input()}]

  @doc """
  Benchee options that override the defaults of the runner, such as `:time` or `:warmup`.

  In `--quick` mode the runner ignores `:time` and `:warmup` and applies the rest.
  """
  @callback options() :: keyword()

  @doc "Runs once before the suite, for example to start more servers."
  @callback setup() :: :ok

  @doc "Runs once after the suite, to undo what `c:setup/0` did."
  @callback teardown() :: :ok

  @optional_callbacks options: 0, setup: 0, teardown: 0
end
