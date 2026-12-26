defmodule PdfExtractor.MixProject do
  use Mix.Project

  @app :pdf_extractor
  @name "PdfExtractor"
  @version "0.11.0"
  @source_url "https://github.com/nelsonmestevao/pdf_extractor"

  def project do
    [
      name: @name,
      app: @app,
      version: @version,
      elixir: "~> 1.15",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      deps: deps(),
      description: description(),
      package: package(),
      docs: docs(),
      aliases: aliases(),
      dialyzer: dialyzer(),
      source_url: @source_url
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  def cli do
    [preferred_envs: [bench: :bench]]
  end

  defp elixirc_paths(:bench), do: ["lib", "bench/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp deps do
    [
      {:pythonx, "~> 0.4.12"},

      # benchmarks
      {:benchee, "~> 1.5", only: :bench},
      {:benchee_html, "~> 1.0", only: :bench},
      {:benchee_markdown, "~> 0.3.4", only: :bench},
      {:owl, "~> 0.13.1", only: [:bench, :dev]},

      # tools
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:doctest_formatter, "~> 0.4.1", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false},
      {:igniter, "~> 0.9", only: :dev, runtime: false},
      {:styler, "~> 1.12", only: [:dev, :test], runtime: false}
    ]
  end

  defp aliases do
    [
      bench: ["run bench/run.exs"],
      "lint.dialyzer": ["dialyzer --format dialyxir"]
    ]
  end

  defp description do
    """
    Extract text, words, tables and metadata from PDF files, and render pages to PNG,
    using Python's pdfplumber.
    """
  end

  defp package do
    [
      name: @app,
      files: ~w(lib mix.exs README.md LICENSE CHANGELOG*),
      licenses: ["MIT"],
      links: %{
        "GitHub" => @source_url,
        "Changelog" => "#{@source_url}/blob/main/CHANGELOG.md"
      },
      maintainers: ["Nelson Estevão <nelsonmestevao@proton.me>"]
    ]
  end

  defp docs do
    [
      main: "readme",
      name: @name,
      source_ref: "v#{@version}",
      source_url: @source_url,
      extras: ["README.md"] ++ guides() ++ ["CHANGELOG.md", "LICENSE"] ++ benchmarks(),
      groups_for_extras: [Guides: ~r"^guides/[^/]+\.md$", Benchmarks: ~r"^guides/benchmarks/"],
      assets: %{"guides/benchmarks/html" => "benchmarks"}
    ]
  end

  defp guides do
    [
      "guides/getting-started.md",
      "guides/pages-and-areas.md",
      "guides/text-and-words.md",
      "guides/tables.md",
      "guides/links-and-annotations.md",
      "guides/characters-images-and-shapes.md",
      "guides/tagged-pdfs.md",
      "guides/rendering.md",
      "guides/errors-and-timeouts.md",
      "guides/deployment.md"
    ]
  end

  # `mix bench` writes one report per suite next to the overview.
  defp benchmarks do
    overview = "guides/benchmarks/overview.md"
    reports = Enum.sort(Path.wildcard("guides/benchmarks/*.md") -- [overview])

    [{overview, title: "Overview", filename: "benchmarks-overview"}] ++
      Enum.map(reports, &{&1, filename: "benchmarks-" <> Path.basename(&1, ".md")})
  end

  defp dialyzer do
    [
      flags: [:no_opaque],
      list_unused_filters: true,
      plt_add_deps: :apps_tree,
      plt_add_apps: [:ex_unit, :iex, :mix],
      plt_file: {:no_warn, "priv/plts/elixir-#{System.version()}-erlang-otp-#{System.otp_release()}.plt"}
    ]
  end
end
