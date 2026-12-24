defmodule PdfExtractor.Bench.Progress do
  @moduledoc """
  Shows which scenario of a suite is running and how many are left.

  Benchee calls this module in place of its own printer, once before each scenario. In a terminal
  it redraws one block. Elsewhere it prints one line per scenario. It draws nothing while a
  scenario runs, so it does not disturb the measurements.
  """

  use Agent

  alias PdfExtractor.Bench.Terminal

  @bar_width 30
  @fast_warning "Some calls are so fast that the clock cannot time them well.\n"

  @doc "Starts to follow a suite. `heading` names it."
  def start(heading) do
    {:ok, _pid} = Agent.start_link(fn -> %{heading: heading, fast?: false} end, name: __MODULE__)

    if Terminal.interactive?() do
      Owl.LiveScreen.add_block(__MODULE__, state: heading)
    else
      Terminal.puts(["\n", heading])
    end

    :ok
  end

  @doc "Stops and leaves `message` on the screen as the outcome of the suite."
  def stop(message) do
    %{heading: heading, fast?: fast?} = Agent.get(__MODULE__, & &1)
    :ok = Agent.stop(__MODULE__)
    message = if fast?, do: [message, Owl.Data.tag(@fast_warning, :yellow)], else: message

    if Terminal.interactive?() do
      Owl.LiveScreen.update(__MODULE__, [heading, "\n", message])
      Owl.LiveScreen.flush()
    else
      Terminal.puts(message)
    end
  end

  @doc "Stops and leaves the screen as it is, so the error that a job printed stays readable."
  def abort do
    :ok = Agent.stop(__MODULE__)
    if Terminal.interactive?(), do: Owl.LiveScreen.flush(), else: :ok
  end

  # What Benchee calls.

  @doc false
  def configuration_information(%{scenarios: scenarios, configuration: configuration}) do
    Agent.update(__MODULE__, fn state ->
      Map.merge(state, %{
        total: length(scenarios),
        started: 0,
        scenario_time: configuration.warmup + configuration.time
      })
    end)
  end

  @doc false
  def benchmarking(job_name, input_name, _config) do
    state =
      Agent.get_and_update(__MODULE__, fn state ->
        state = %{state | started: state.started + 1}
        {state, state}
      end)

    scenario = [job_name, " on ", input_name]

    if Terminal.interactive?() do
      Owl.LiveScreen.update(__MODULE__, block(state, scenario))
    else
      Terminal.puts("  #{state.started}/#{state.total} #{scenario}")
    end
  end

  @doc false
  def fast_warning do
    Agent.update(__MODULE__, &%{&1 | fast?: true})
  end

  @doc false
  def function_call_overhead(_overhead), do: :ok

  defp block(%{started: started, total: total} = state, scenario) do
    done = started - 1
    filled = div(@bar_width * done, total)
    left = Terminal.duration((total - done) * state.scenario_time)

    [
      state.heading,
      "\n",
      Owl.Data.tag(String.duplicate("█", filled), :green),
      Owl.Data.tag(String.duplicate("░", @bar_width - filled), :faint),
      " #{done} of #{total} scenarios done, about #{left} left\n",
      Owl.Data.tag("running ", :faint),
      scenario
    ]
  end
end
