defmodule PdfExtractor.Bench.TerminalTable do
  @moduledoc """
  A Benchee formatter that prints one table per input, with the fastest scenario on top.

  The fastest scenario is green and the slowest is red.
  """

  @behaviour Benchee.Formatter

  alias Benchee.Conversion
  alias Benchee.Conversion.DeviationPercent
  alias Benchee.Conversion.Format
  alias Benchee.Conversion.Scale
  alias PdfExtractor.Bench.Terminal

  @columns ["name", "ips", "average", "deviation", "median", "99th %", "samples", "slower"]

  @impl true
  def format(suite, _options) do
    # Benchee has already grouped the scenarios by input and sorted them by speed.
    suite.scenarios
    |> Enum.chunk_by(& &1.input_name)
    |> Enum.map(fn [%{input_name: input_name} | _rest] = scenarios ->
      units = Conversion.units(scenarios, suite.configuration.unit_scaling)
      [Owl.Data.tag(input_name, :bright), "\n", table(scenarios, units), "\n"]
    end)
  end

  @impl true
  def write(tables, _options), do: Enum.each(tables, &Terminal.puts/1)

  defp table(scenarios, units) do
    cells = Enum.map(scenarios, &cells(&1, units))

    widths =
      Enum.zip_with([@columns | cells], fn column ->
        column |> Enum.map(&String.length/1) |> Enum.max()
      end)

    [header | rows] = Enum.map([@columns | cells], &align(&1, widths))

    # Owl sorts the columns by key, so the position comes first.
    keys = Enum.with_index(header, fn label, position -> {position, label} end)

    rows
    |> Enum.zip_with(colours(length(rows)), fn row, colour ->
      keys |> Enum.zip(Enum.map(row, &Owl.Data.tag(&1, colour))) |> Map.new()
    end)
    |> Owl.Table.new(
      padding_x: 1,
      border_style: :solid_rounded,
      render_cell: [header: fn {_position, label} -> Owl.Data.tag(label, :faint) end]
    )
  end

  defp cells(scenario, units) do
    statistics = scenario.run_time_data.statistics

    [
      scenario.name,
      scale(statistics.ips, units.ips),
      scale(statistics.average, units.run_time),
      DeviationPercent.format(statistics.std_dev_ratio),
      scale(statistics.median, units.run_time),
      scale(statistics.percentiles[99], units.run_time),
      Integer.to_string(statistics.sample_size),
      slower(statistics.relative_more)
    ]
  end

  defp scale(value, unit), do: Format.format({Scale.scale(value, unit), unit})

  # Benchee leaves the fastest scenario without a comparison.
  defp slower(nil), do: ""
  defp slower(:infinity), do: "∞"
  defp slower(factor), do: :erlang.float_to_binary(factor, decimals: 2) <> "x"

  defp align([name | numbers], [width | widths]) do
    [String.pad_trailing(name, width) | Enum.zip_with(numbers, widths, &String.pad_leading/2)]
  end

  defp colours(1), do: [:default_color]
  defp colours(count), do: [:green] ++ List.duplicate(:default_color, count - 2) ++ [:red]
end
