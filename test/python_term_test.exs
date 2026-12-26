defmodule PdfExtractor.PythonTermTest do
  use ExUnit.Case

  alias PdfExtractor.PythonTerm

  setup do
    start_supervised!({PdfExtractor, []})

    :ok
  end

  # Encodes a Python expression and decodes it in Elixir.
  defp round_trip(expression) do
    expression |> encode() |> PythonTerm.decode()
  end

  defp encode(expression) do
    {bytes, _globals} = Pythonx.eval("#{PythonTerm.encoder()}\nencode_term(#{expression})", %{})

    Pythonx.decode(bytes)
  end

  test "encodes a value as one binary" do
    assert is_binary(encode("[('a', 1.0)]"))
  end

  test "keeps empty lists, tuples and strings" do
    assert round_trip("[]") == []
    assert round_trip("()") == {}
    assert round_trip("''") == ""
    assert round_trip("[[], [[]], ((), '')]") == [[], [[]], {{}, ""}]
  end

  test "keeps the order and nesting of lists and tuples" do
    assert round_trip("[('a', 1.0), ('b', 2.0, ['c', 'd'])]") == [
             {"a", 1.0},
             {"b", 2.0, ["c", "d"]}
           ]
  end

  test "keeps lists with more than 255 items" do
    assert round_trip("[str(i) for i in range(70_000)]") == Enum.map(0..69_999, &to_string/1)
  end

  test "turns None into nil and keeps the string nil" do
    assert round_trip("[['a', None], [None, 'nil']]") == [["a", nil], [nil, "nil"]]
  end

  test "turns True and False into booleans and keeps the strings" do
    assert round_trip("[True, False, 'true', (False, None)]") == [true, false, "true", {false, nil}]
  end

  test "keeps integers of any size, apart from floats" do
    integers = [0, 1, 255, 256, -1, -256, 2_147_483_647, -2_147_483_648, 2_147_483_648, -2_147_483_649]
    assert round_trip(inspect(integers)) == integers
    assert round_trip("[2 ** 64, -(2 ** 64), 10 ** 700, -(10 ** 700)]") == [2 ** 64, -(2 ** 64), 10 ** 700, -(10 ** 700)]
    assert "[1, 1.0]" |> round_trip() |> Enum.map(&is_integer/1) == [true, false]
  end

  test "keeps text outside ASCII" do
    assert round_trip(~S|["Söhne €", "\u2702", "e\u0301", "日本語", "\U0001F600", "\x00"]|) ==
             ["Söhne €", "\u2702", "e\u0301", "日本語", "\u{1F600}", <<0>>]
  end

  test "keeps strings longer than 65,535 bytes" do
    assert round_trip("'€' * 70_000") == String.duplicate("€", 70_000)
  end

  test "keeps every bit of a float" do
    floats = [0.0, -0.0, 0.1, -0.1, 1 / 3, -72.024, 1.0e300, -1.0e300, 5.0e-324, 123_456_789_012_345.67]
    decoded = round_trip("[0.0, -0.0, 0.1, -0.1, 1 / 3, -72.024, 1e300, -1e300, 5e-324, 123456789012345.67]")

    assert Enum.map(decoded, &<<&1::float>>) == Enum.map(floats, &<<&1::float>>)
  end

  test "raises for values it does not know" do
    assert_raise Pythonx.Error, ~r/TypeError.*cannot encode set/s, fn -> encode("[{'a'}]") end
  end
end
