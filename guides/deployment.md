# Deployment

For a release or Docker image, decide when to download Python and its
packages. Let the server fetch them on first start, or [prepare the
cache at build time](#start-without-network-access) for an offline host.

Keep the Pythonx [native library](https://github.com/livebook-dev/pythonx/blob/v0.4.12/lib/pythonx/nif.ex#L4-L12)
in the release. On Linux this is `libpythonx.so` in the Pythonx `priv`
directory. Pythonx loads Python into the same OS process as the BEAM.

## What happens at startup

The [supervisor](getting-started.md#start-the-server) waits for
PdfExtractor to start. The server calls
[`Pythonx.uv_init/2`](https://github.com/livebook-dev/pythonx/blob/v0.4.12/lib/pythonx.ex#L82-L105)
at runtime. Pythonx also offers a [compile-time setup](https://github.com/livebook-dev/pythonx/blob/v0.4.12/lib/pythonx/application.ex#L24-L38).
PdfExtractor uses the runtime cache, so building a Mix release alone
leaves out the Python environment it needs.

On a host with an empty cache, the following steps run before the first
PDF request.

1. Pythonx writes a `pyproject.toml` file with the versions PdfExtractor
   requests. It [downloads uv from GitHub](https://github.com/livebook-dev/pythonx/blob/v0.4.12/lib/pythonx/uv.ex#L175-L218)
   for the host platform.
2. Pythonx runs [`uv sync --managed-python --no-config`](https://github.com/livebook-dev/pythonx/blob/v0.4.12/lib/pythonx/uv.ex#L32-L49).
   uv installs its own Python and creates a virtual environment with
   pdfplumber and its dependencies. You can skip installing Python
   and uv yourself.
3. Pythonx [loads the Python library and packages](https://github.com/livebook-dev/pythonx/blob/v0.4.12/lib/pythonx/uv.ex#L81-L164).
   Later starts skip the download and sync if the project directory exists.

PdfExtractor uses uv 0.14.0, Python 3.15 and pdfplumber 0.11.11.
The function PdfExtractor.PdfPlumber.start/0 in
`lib/pdf_extractor/pdf_plumber.ex` sets these versions. They can change
between releases, so prepare the cache with the code you plan to deploy.
PdfExtractor 0.11.0 on Hex used uv 0.12.24, Python 3.14 and pdfplumber 0.11.10.

## Allow downloads on first start

Give the app user a writable cache where it can run uv and load shared
libraries. Include CA certificates for HTTPS. Allow access to GitHub
releases for uv, `releases.astral.sh` for Python, and `pypi.org` and
`files.pythonhosted.org` for packages. Allow redirects from those hosts.

To change the defaults, set these variables before you start the app.

| Variable | When to set it |
| --- | --- |
| `PYTHONX_CACHE_DIR` | Choose a fixed path for the uv executable, Python and the project environment. |
| `XDG_CACHE_HOME` | On Linux, Pythonx uses `$XDG_CACHE_HOME/pythonx` when `PYTHONX_CACHE_DIR` is unset. The default is `~/.cache/pythonx`. |
| `UV_CACHE_DIR` | Choose a separate path for uv's download cache. On Linux this is typically `~/.cache/uv`. |
| `UV_OFFLINE` | Set to `1` to stop uv from using the network. Pythonx can still download uv itself. |
| `HTTPS_PROXY` or `https_proxy` | Use a [proxy for the uv download](https://github.com/livebook-dev/pythonx/blob/v0.4.12/lib/pythonx/utils.ex#L63-L85). Pythonx checks the uppercase name first. |

Pythonx sets `UV_PYTHON_INSTALL_DIR` itself. To move the installed
interpreter, set `PYTHONX_CACHE_DIR`. Pythonx 0.4.12 uses these
[paths](https://github.com/livebook-dev/pythonx/blob/v0.4.12/lib/pythonx/uv.ex#L54-L74)
under that directory for uv 0.14.0.

- `0.4.12/uv/0.14.0/bin/uv` holds the package manager.
- `0.4.12/uv/0.14.0/python/` holds the Python installation.
- `0.4.12/uv/0.14.0/projects/<id>/.venv/` holds the installed packages.

Pythonx derives the project ID from the project settings, including
the PdfExtractor version. An upgrade can trigger a new download.

## Start without network access

1. Use a build host with the same OS, CPU architecture and system
   libraries as the target. Set `PYTHONX_CACHE_DIR` to an absolute path
   you can keep in the final image.
2. With network access and the production dependencies in place, run
   this command from your app's root. It starts PdfExtractor without
   starting the rest of your app.

   ```sh
   MIX_ENV=prod mix run --no-start -e '
     {:ok, _} = Application.ensure_all_started(:pdf_extractor)
     {:ok, _} = PdfExtractor.start_link()
     IO.puts("PdfExtractor started")
   '
   # PdfExtractor started
   ```

   Even with `--no-start`, Mix reads `config/runtime.exs`. If that file
   requires variables such as `DATABASE_URL`, set valid placeholder
   values for this command only.

3. Copy the release and the full Pythonx cache into the final image.
   Keep the cache at the same path, preserve symlinks and set
   `PYTHONX_CACHE_DIR` there too. Give the app user access to the files.
   Copying only `UV_CACHE_DIR` leaves out the installed environment.
4. Start the release with network access off. Read a [sample PDF](getting-started.md#read-a-file)
   to check that Python can load pdfplumber.

If startup fails on a missing `.venv/pyvenv.cfg`, check for an incomplete
copy. Pythonx skips setup as soon as it sees the project directory.
Rebuild with an empty Pythonx cache and copy the full directory again.

## Limit memory use

Python runs inside the same OS process as the BEAM, so a PDF that uses
too much memory can take the whole node down. Two limits make the
functions return `{:error, exception}` for some of these files instead.
These are the defaults. Change them in your config.

```elixir
config :pdf_extractor,
  # The largest image to draw, in pixels.
  max_pixels: 50_000_000,
  # The largest size of one stream of the PDF once unpacked, in bytes.
  max_stream_bytes: 100_000_000
```

`PdfExtractor.render_pages/3` draws the full page and then cuts out the
area, so `:max_pixels` counts the full page. A small area with a large
`:width` can go over it. Drawing takes about 16 bytes per pixel at the
peak, so the default needs around 750 MB. Use a lower `:max_pixels` on
a small server.

`:max_stream_bytes` counts the output of each Flate, LZW or RunLength
stream on its own. It does not cover `PdfExtractor.render_pages/3`,
where a different library unpacks the streams.

With `repair: true`, [Ghostscript](errors-and-timeouts.md#repair-a-damaged-pdf)
reads the file first, as a separate program. Neither limit covers it.

These limits stop some hostile files, not all. A PDF of a few hundred
bytes can still use up the memory or keep the server busy for minutes,
in every function. If you accept files from strangers, run PdfExtractor
on a separate node with its own memory limit, so that a crash there does
not take your app down.

## Plan for queued calls

Each PdfExtractor server runs one call at a time. A long render can
delay a short text request to the same server. Time in the queue counts
toward the caller's timeout, which defaults to 5,000 ms. See
[Errors and timeouts](errors-and-timeouts.md).

Renders also take turns across all servers, because PDFium, the library
that draws the images, is not thread-safe. The wait for a turn counts
toward the timeout too.

## Upgrade nodes that share a server

A node that calls a PdfExtractor server on another node needs the same
version of this library as that node. Upgrade the nodes that run the
server first.
