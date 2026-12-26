# The repair tests need Ghostscript, which the machine may not have.
exclude = if System.find_executable("gs"), do: [], else: [:ghostscript]

ExUnit.start(exclude: exclude)
