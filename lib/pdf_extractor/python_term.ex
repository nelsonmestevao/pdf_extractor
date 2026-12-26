defmodule PdfExtractor.PythonTerm do
  @moduledoc false

  # `Pythonx.decode/1` makes a NIF call and a tracked object for every value, which
  # is slow for the thousands of values in the words of a page. Instead, Python
  # writes them all into one bytes value in the Erlang external term format:
  # https://www.erlang.org/doc/apps/erts/erl_ext_dist.html
  @encoder """
  import struct

  def encode_term(value):
      out = bytearray([131])
      write_term(out, value)
      return bytes(out)

  def write_term(out, value):
      if isinstance(value, float):
          out += struct.pack(">Bd", 70, value)
      elif value is True:
          out += b"w\\x04true"
      elif value is False:
          out += b"w\\x05false"
      elif isinstance(value, int):
          if 0 <= value <= 255:
              out += struct.pack(">BB", 97, value)
          elif -2147483648 <= value <= 2147483647:
              out += struct.pack(">Bi", 98, value)
          else:
              digits = abs(value).to_bytes((abs(value).bit_length() + 7) // 8, "little")
              out += struct.pack(">BIB", 111, len(digits), value < 0)
              out += digits
      elif isinstance(value, str):
          text = value.encode("utf-8")
          out += struct.pack(">BI", 109, len(text))
          out += text
      elif value is None:
          out += b"w\\x03nil"
      elif isinstance(value, tuple):
          out += struct.pack(">BI", 105, len(value))
          for item in value:
              write_term(out, item)
      elif isinstance(value, list):
          if value:
              out += struct.pack(">BI", 108, len(value))
              for item in value:
                  write_term(out, item)
          out.append(106)
      else:
          raise TypeError(f"cannot encode {type(value).__name__}")
  """

  @doc """
  Python source of `encode_term(value)`, which takes floats, integers, strings, booleans, `None`,
  tuples and lists.
  """
  @spec encoder() :: String.t()
  def encoder, do: @encoder

  @spec decode(binary()) :: term()
  def decode(bytes), do: :erlang.binary_to_term(bytes, [:safe])
end
