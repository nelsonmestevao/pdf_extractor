defmodule PdfExtractor.Bench.Environment do
  @moduledoc """
  When and on what the benchmarks run.

  The runner prints it and every report repeats it, because a number means little without it.
  """

  @doc """
  Labels and values, in the order to show them.

  Python must be up, so start a `PdfExtractor` server first.
  """
  @spec rows() :: [{String.t(), String.t()}]
  def rows do
    system = Benchee.system(Benchee.init()).system
    {python, pdfplumber} = python_versions()

    [
      {"Date", Calendar.strftime(DateTime.utc_now(), "%Y-%m-%d %H:%M UTC")},
      {"Commit", commit()},
      {"Machine", "#{system.cpu_speed}, #{system.num_cores} cores, #{system.available_memory} memory"},
      {"System", "#{system.os} #{os_version()}"},
      {"Elixir", "#{system.elixir} on Erlang/OTP #{system.erlang}"},
      {"Python", python},
      {"pdfplumber", pdfplumber}
    ]
  end

  @doc """
  The load average of the last minute: how many processes ran or waited for a core, on average.

  Returns `nil` on systems without `/proc/loadavg`, such as macOS.
  """
  @spec load() :: float() | nil
  def load do
    case File.read("/proc/loadavg") do
      {:ok, content} -> content |> String.split() |> hd() |> String.to_float()
      {:error, _reason} -> nil
    end
  end

  @doc "A load as text."
  def format_load(nil), do: "not available"
  def format_load(load), do: :erlang.float_to_binary(load, decimals: 2)

  @doc "The load above which other work on the machine is likely to change the numbers."
  def busy_load, do: System.schedulers_online() / 2

  defp python_versions do
    {versions, _globals} =
      Pythonx.eval(
        """
        import platform
        import pdfplumber

        (platform.python_version(), pdfplumber.__version__)
        """,
        %{}
      )

    Pythonx.decode(versions)
  end

  defp commit do
    sha = git(["rev-parse", "--short", "HEAD"])

    # Only the files that can change a number count. The reports themselves do not.
    case git(["status", "--porcelain", "--", "bench", "lib", "priv", "mix.exs", "mix.lock"]) do
      "" -> sha
      _changes -> sha <> " with uncommitted changes"
    end
  end

  defp git(args) do
    {output, 0} = System.cmd("git", args)
    String.trim(output)
  end

  defp os_version do
    case :os.version() do
      {major, minor, patch} -> "#{major}.#{minor}.#{patch}"
      version -> to_string(version)
    end
  end
end
