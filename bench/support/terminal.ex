defmodule PdfExtractor.Bench.Terminal do
  @moduledoc """
  Prints to the terminal, or as plain text when the output goes to a file or a pipe.
  """

  alias Benchee.Conversion.Duration

  @second 1_000_000_000

  @doc "Makes sure that box borders and units print right, even when the locale is not UTF-8."
  def setup, do: :io.setopts(:standard_io, encoding: :unicode)

  @doc "Whether lines on the screen can be redrawn."
  def interactive?, do: IO.ANSI.enabled?() and Owl.IO.columns() != nil

  @doc "Prints `t:Owl.Data.t/0`, without colours when the output does not support them."
  def puts(data) do
    data = if IO.ANSI.enabled?(), do: data, else: Owl.Data.untag(data)
    Owl.IO.puts(data)
  end

  @doc "Prints a box with one line per item. An item is `t:Owl.Data.t/0` or a `{label, value}` pair."
  def box(title, items, colour) do
    for_result = for({label, _value} <- items, do: String.length(label))
    width = Enum.max(for_result, fn -> 0 end)

    items
    |> Enum.map(fn
      {label, value} -> [Owl.Data.tag(String.pad_trailing(label, width + 2), :faint), value]
      line -> line
    end)
    |> Owl.Data.unlines()
    |> Owl.Box.new(
      title: " #{title} ",
      padding_x: 1,
      border_style: :solid_rounded,
      border_tag: colour
    )
    |> puts()
  end

  @doc "Nanoseconds as text, to the second, such as `\"1 min 24 s\"`."
  def duration(nanoseconds) do
    nanoseconds |> Kernel./(@second) |> ceil() |> Kernel.*(@second) |> Duration.format_human()
  end
end
