defmodule PdfExtractorTest do
  use ExUnit.Case, async: true

  setup do
    pid = start_supervised!({PdfExtractor, []})

    {:ok, %{pid: pid}}
  end

  doctest PdfExtractor

  @test_file_path "priv/fixtures/fatura.pdf"
  @encrypted_file_path "priv/fixtures/fatura-encrypted.pdf"
  # What opens the encrypted file.
  @encrypted_file_unlock "secret"
  # Built by hand: a 612x792 MediaBox with /CropBox [100 100 400 500], so 300x400 points are visible.
  @cropbox_file_path "priv/fixtures/cropbox.pdf"
  # Not the password of any file. The tests look for it in errors and logs.
  @fake_password "hunter2"
  @test_file_content %{
    0 =>
      "Text Example Bill FATURA\n# 2025010002\nData: Jun 21, 2025\nProjeto de lei para:\nSaldo devedor: 1 525,59 €\nElixir Company\nItem Quantidade Avaliar Quantia\nTrabalho 1 1 500,00 € 1 500,00 €\nMais trabalho 1 25,59 € 25,59 €\nSubtotal: 1 525,59 €\nImposto (0%): 0,00 €\nTotal: 1 525,59 €",
    1 =>
      "✂\nReceipt Payment part Account / Payable to\nCH4431999123000889012\n✂\nMax Muster & Söhne\nAccount / Payable to\nCH4431999123000889012 Musterstrasse 123\nMax Muster & Söhne 8000 Seldwyla\nMusterstrasse 123\n8000 Seldwyla\nReference\n210000000003139471430009017\nReference\n210000000003139471430009017\nAdditional information\nBestellung vom 15.10.2020\nPayable by (name/address)\nSimon Muster\nPayable by (name/address)\nMusterstrasse 1\nCurrency Amount\nSimon Muster\n8000 Seldwyla\nCHF 1 949.75 Musterstrasse 1\n8000 Seldwyla\nCurrency Amount\nCHF 1 949.75\nAcceptance point"
  }

  @table_rows_with_layout "      Trabalho                                     1          1 500,00 € 1 500,00 €\n      Mais trabalho                                1            25,59 €   25,59 € "

  test "start_link/1 has default values for options and can be restarted", %{pid: pid} do
    assert PdfExtractor.start_link() == {:error, {:already_started, pid}}

    stop_supervised!(PdfExtractor)

    assert {:ok, new_pid} = PdfExtractor.start_link([])
    stop_on_exit(new_pid)
    assert is_pid(new_pid)
    assert new_pid != pid
  end

  test "extracts text using a custom server name" do
    {:ok, pid} = PdfExtractor.start_link(name: :custom_pdf)

    assert {:ok, result} = PdfExtractor.extract_text(@test_file_path, [], name: :custom_pdf)
    assert result == @test_file_content

    GenServer.stop(pid)

    assert catch_exit(PdfExtractor.extract_text(@test_file_path, [], name: :custom_pdf))
  end

  test "two servers with different names run under one supervisor" do
    stop_supervised!(PdfExtractor)

    children = [PdfExtractor, {PdfExtractor, name: :second_pdf}]
    start = {Supervisor, :start_link, [children, [strategy: :one_for_one]]}
    supervisor = start_supervised!(%{id: :supervisor, start: start, type: :supervisor})

    ids = for {id, _pid, _type, _modules} <- Supervisor.which_children(supervisor), do: id
    assert Enum.sort(ids) == [PdfExtractor, :second_pdf]

    assert {:ok, %{0 => _text}} = PdfExtractor.extract_text(@test_file_path, 0)
    assert {:ok, %{0 => _text}} = PdfExtractor.extract_text(@test_file_path, 0, name: :second_pdf)
  end

  test "a server without a name keeps the default child id" do
    assert PdfExtractor.child_spec([]).id == PdfExtractor
    assert PdfExtractor.child_spec(name: nil).id == PdfExtractor
  end

  test "every public function has a spec" do
    {:docs_v1, _, _, _, _, _, docs} = Code.fetch_docs(PdfExtractor)
    public = for {{:function, name, arity}, _, _, doc, _} <- docs, doc != :hidden, do: {name, arity}

    {:ok, specs} = Code.Typespec.fetch_specs(PdfExtractor)
    with_spec = for {name_and_arity, _} <- specs, do: name_and_arity

    assert {:extract_text, 3} in public
    assert public -- with_spec == []
  end

  describe "extract_text/3" do
    test "extracts text from all pages when no page numbers specified" do
      assert {:ok, result} = PdfExtractor.extract_text(@test_file_path)

      for {page_num, text} <- result do
        assert is_integer(page_num)
        assert is_binary(text)
        assert text == @test_file_content[page_num]
      end

      assert {:ok, result} = PdfExtractor.extract_text(@test_file_path, [])

      for {page_num, text} <- result do
        assert is_integer(page_num)
        assert is_binary(text)
        assert text == @test_file_content[page_num]
      end
    end

    test "extracts text from single page when integer provided" do
      assert {:ok, result} = PdfExtractor.extract_text(@test_file_path, 0)

      assert is_map(result)
      assert Map.keys(result) == [0]
      assert result[0] == @test_file_content[0]
    end

    test "extracts text from specified pages when list provided" do
      assert {:ok, result} = PdfExtractor.extract_text(@test_file_path, [1])

      assert is_map(result)
      assert Map.keys(result) == [1]
      assert result[1] == @test_file_content[1]

      assert {:ok, result} = PdfExtractor.extract_text(@test_file_path, [0, 1])

      assert is_map(result)
      assert Map.keys(result) == [0, 1]
      assert result == @test_file_content
    end

    test "handles different area specifications for different pages" do
      areas = %{
        0 => {0, 0, 300, 200},
        1 => [{0, 0, 300, 400}, {0, 270, 595, 840}]
      }

      assert PdfExtractor.extract_text(@test_file_path, areas) ==
               {:ok,
                %{
                  0 => "Text Example Bill\nProjeto de lei para:\nElixir Company",
                  1 => [
                    "",
                    "✂\nReceipt Payment part Account / Payable to\nCH4431999123000889012\n✂\nMax Muster & Söhne\nAccount / Payable to\nCH4431999123000889012 Musterstrasse 123\nMax Muster & Söhne 8000 Seldwyla\nMusterstrasse 123\n8000 Seldwyla\nReference\n210000000003139471430009017\nReference\n210000000003139471430009017\nAdditional information\nBestellung vom 15.10.2020\nPayable by (name/address)\nSimon Muster\nPayable by (name/address)\nMusterstrasse 1\nCurrency Amount\nSimon Muster\n8000 Seldwyla\nCHF 1 949.75 Musterstrasse 1\n8000 Seldwyla\nCurrency Amount\nCHF 1 949.75\nAcceptance point"
                  ]
                }}
    end

    test "handles empty page list" do
      assert PdfExtractor.extract_text(@test_file_path, []) == {:ok, @test_file_content}
    end

    test "returns error for non-existent file" do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_text("non_existent_file.pdf")
    end

    test "pages outside the range are just ignored" do
      assert PdfExtractor.extract_text(@test_file_path, [999]) == {:ok, %{}}
    end

    test "pages outside the range don't shift the remaining pages" do
      assert PdfExtractor.extract_text(@test_file_path, [999, 1]) ==
               {:ok, %{1 => @test_file_content[1]}}

      assert PdfExtractor.extract_text(@test_file_path, %{-1 => nil, 0 => nil}) ==
               {:ok, %{0 => @test_file_content[0]}}
    end

    test "returns error for invalid pages without crashing the server", %{pid: pid} do
      assert {:error, %FunctionClauseError{}} = PdfExtractor.extract_text(@test_file_path, "0")
      assert Process.alive?(pid)
      assert PdfExtractor.extract_text(@test_file_path) == {:ok, @test_file_content}
    end

    test "keeps the position of the text on the page when layout is true" do
      area = %{0 => {0, 220, 595, 250}}

      assert PdfExtractor.extract_text(@test_file_path, area, layout: true) ==
               {:ok, %{0 => @table_rows_with_layout}}

      assert PdfExtractor.extract_text(@test_file_path, area, layout: false) ==
               PdfExtractor.extract_text(@test_file_path, area)
    end

    test "raises when layout is not a boolean" do
      assert_raise ArgumentError, ~r/expected :layout to be a boolean/, fn ->
        PdfExtractor.extract_text(@test_file_path, [], layout: "yes")
      end
    end
  end

  describe "extract_text_from_binary/3" do
    setup do
      [test_file_binary_content: File.read!(@test_file_path)]
    end

    test "extracts text from all pages when no page numbers specified", %{
      test_file_binary_content: test_file_binary_content
    } do
      assert {:ok, result} = PdfExtractor.extract_text_from_binary(test_file_binary_content)

      for {page_num, text} <- result do
        assert is_integer(page_num)
        assert is_binary(text)
        assert text == @test_file_content[page_num]
      end

      assert {:ok, result} = PdfExtractor.extract_text_from_binary(test_file_binary_content, [])

      for {page_num, text} <- result do
        assert is_integer(page_num)
        assert is_binary(text)
        assert text == @test_file_content[page_num]
      end
    end

    test "extracts text from single page when integer provided", %{
      test_file_binary_content: test_file_binary_content
    } do
      assert {:ok, result} = PdfExtractor.extract_text_from_binary(test_file_binary_content, 0)

      assert is_map(result)
      assert Map.keys(result) == [0]
      assert result[0] == @test_file_content[0]
    end

    test "extracts text from specified pages when list provided", %{
      test_file_binary_content: test_file_binary_content
    } do
      assert {:ok, result} = PdfExtractor.extract_text_from_binary(test_file_binary_content, [1])

      assert is_map(result)
      assert Map.keys(result) == [1]
      assert result[1] == @test_file_content[1]

      assert {:ok, result} =
               PdfExtractor.extract_text_from_binary(test_file_binary_content, [0, 1])

      assert is_map(result)
      assert Map.keys(result) == [0, 1]
      assert result == @test_file_content
    end

    test "handles different area specifications for different pages", %{
      test_file_binary_content: test_file_binary_content
    } do
      areas = %{
        0 => {0, 0, 300, 200},
        1 => [{0, 0, 300, 400}, {0, 270, 595, 840}]
      }

      assert PdfExtractor.extract_text_from_binary(test_file_binary_content, areas) ==
               {:ok,
                %{
                  0 => "Text Example Bill\nProjeto de lei para:\nElixir Company",
                  1 => [
                    "",
                    "✂\nReceipt Payment part Account / Payable to\nCH4431999123000889012\n✂\nMax Muster & Söhne\nAccount / Payable to\nCH4431999123000889012 Musterstrasse 123\nMax Muster & Söhne 8000 Seldwyla\nMusterstrasse 123\n8000 Seldwyla\nReference\n210000000003139471430009017\nReference\n210000000003139471430009017\nAdditional information\nBestellung vom 15.10.2020\nPayable by (name/address)\nSimon Muster\nPayable by (name/address)\nMusterstrasse 1\nCurrency Amount\nSimon Muster\n8000 Seldwyla\nCHF 1 949.75 Musterstrasse 1\n8000 Seldwyla\nCurrency Amount\nCHF 1 949.75\nAcceptance point"
                  ]
                }}
    end

    test "handles empty page list", %{test_file_binary_content: test_file_binary_content} do
      assert PdfExtractor.extract_text_from_binary(test_file_binary_content, []) ==
               {:ok, @test_file_content}
    end

    test "pages outside the range are just ignored", %{
      test_file_binary_content: test_file_binary_content
    } do
      assert PdfExtractor.extract_text_from_binary(test_file_binary_content, [999]) == {:ok, %{}}
    end

    test "pages outside the range don't shift the remaining pages", %{
      test_file_binary_content: test_file_binary_content
    } do
      assert PdfExtractor.extract_text_from_binary(test_file_binary_content, [999, 1]) ==
               {:ok, %{1 => @test_file_content[1]}}
    end

    test "returns error for invalid binary without crashing the server", %{pid: pid} do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_text_from_binary("not a pdf")
      assert Process.alive?(pid)
    end

    test "keeps the position of the text on the page when layout is true", %{
      test_file_binary_content: test_file_binary_content
    } do
      area = %{0 => {0, 220, 595, 250}}

      assert PdfExtractor.extract_text_from_binary(test_file_binary_content, area, layout: true) ==
               {:ok, %{0 => @table_rows_with_layout}}
    end
  end

  describe "extract_words/3" do
    test "extracts words with their bounding box from all pages when no page numbers specified" do
      assert {:ok, result} = PdfExtractor.extract_words(@test_file_path)

      assert Map.keys(result) == [0, 1]
      assert length(result[0]) == 52
      assert length(result[1]) == 70

      for {_page_number, words} <- result, word <- words do
        assert %{text: text, left: left, right: right, top: top, bottom: bottom} = word
        assert is_binary(text) and text != ""
        assert is_float(left) and is_float(right) and is_float(top) and is_float(bottom)
        assert left < right
        assert top < bottom
      end

      assert PdfExtractor.extract_words(@test_file_path, []) == {:ok, result}
    end

    test "extracts words from single page when integer provided" do
      assert {:ok, result} = PdfExtractor.extract_words(@test_file_path, 0)

      assert Map.keys(result) == [0]

      assert List.first(result[0]) == %{
               text: "Text",
               left: 48.0,
               right: 67.99875,
               top: 26.64224999999999,
               bottom: 36.39224999999999
             }
    end

    test "extracts words from specified pages when list provided" do
      assert {:ok, result} = PdfExtractor.extract_words(@test_file_path, [1])

      assert Map.keys(result) == [1]
      assert Enum.map(Enum.take(result[1], -2), & &1.text) == ["Acceptance", "point"]
    end

    test "words follow the same reading order as the extracted text" do
      assert {:ok, %{0 => words}} = PdfExtractor.extract_words(@test_file_path, 0)

      assert Enum.map_join(words, " ", & &1.text) ==
               String.replace(@test_file_content[0], "\n", " ")
    end

    test "handles different area specifications for different pages" do
      areas = %{
        0 => {0, 0, 300, 200},
        1 => [{0, 0, 300, 400}, {0, 270, 595, 840}]
      }

      assert {:ok, %{0 => page_0, 1 => [[], page_1_bottom]}} =
               PdfExtractor.extract_words(@test_file_path, areas)

      assert Enum.map(page_0, & &1.text) ==
               ~w(Text Example Bill Projeto de lei para: Elixir Company)

      assert Enum.map(Enum.take(page_1_bottom, -2), & &1.text) == ["Acceptance", "point"]
    end

    test "pages outside the range are just ignored" do
      assert PdfExtractor.extract_words(@test_file_path, [999]) == {:ok, %{}}
    end

    test "returns error for non-existent file" do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_words("non_existent_file.pdf")
    end

    test "adds the font of each word when font is true" do
      area = %{0 => {0, 0, 300, 200}}

      assert {:ok, %{0 => words}} = PdfExtractor.extract_words(@test_file_path, area, font: true)

      assert Enum.map(words, &{&1.text, &1.font_name, &1.font_size}) == [
               {"Text", "NimbusSans-Bold", 9.75},
               {"Example", "NimbusSans-Bold", 9.75},
               {"Bill", "NimbusSans-Bold", 9.75},
               {"Projeto", "NimbusSans-Regular", 9.75},
               {"de", "NimbusSans-Regular", 9.75},
               {"lei", "NimbusSans-Regular", 9.75},
               {"para:", "NimbusSans-Regular", 9.75},
               {"Elixir", "NimbusSans-Bold", 9.75},
               {"Company", "NimbusSans-Bold", 9.75}
             ]

      assert {:ok, %{0 => plain_words}} = PdfExtractor.extract_words(@test_file_path, area)
      refute Enum.any?(plain_words, &Map.has_key?(&1, :font_name))
      assert Enum.map(words, &Map.drop(&1, [:font_name, :font_size])) == plain_words
    end

    test "raises when font is not a boolean" do
      assert_raise ArgumentError, ~r/expected :font to be a boolean/, fn ->
        PdfExtractor.extract_words(@test_file_path, [], font: "yes")
      end
    end

    test "returns error for invalid pages without crashing the server", %{pid: pid} do
      assert {:error, %FunctionClauseError{}} = PdfExtractor.extract_words(@test_file_path, "0")
      assert Process.alive?(pid)
      assert {:ok, %{0 => _, 1 => _}} = PdfExtractor.extract_words(@test_file_path)
    end
  end

  describe "empty areas map" do
    test "gives no pages in every function that takes areas" do
      content = File.read!(@test_file_path)

      assert PdfExtractor.extract_text(@test_file_path, %{}) == {:ok, %{}}
      assert PdfExtractor.extract_text_from_binary(content, %{}) == {:ok, %{}}
      assert PdfExtractor.extract_words(@test_file_path, %{}) == {:ok, %{}}
      assert PdfExtractor.extract_words_from_binary(content, %{}) == {:ok, %{}}
      assert PdfExtractor.extract_tables(@test_file_path, %{}) == {:ok, %{}}
      assert PdfExtractor.extract_tables_from_binary(content, %{}) == {:ok, %{}}
      assert PdfExtractor.render_pages(@test_file_path, %{}) == {:ok, %{}}
      assert PdfExtractor.render_pages_from_binary(content, %{}) == {:ok, %{}}
    end
  end

  describe "areas that cross the page edge" do
    # Hand-built: a 612x792 page. The word "Edge" starts at x = -3 and a table with the
    # cells "A1" and "B1" starts at x = -10.
    @off_page_edge_path "priv/fixtures/off-page-edge.pdf"

    test "the box of a word gives the whole word" do
      assert {:ok, %{0 => [word | _]}} = PdfExtractor.extract_words(@off_page_edge_path)
      assert %{text: "Edge", left: -3.0} = word
      areas = %{0 => {word.left, word.top, word.right, word.bottom}}

      assert PdfExtractor.extract_text(@off_page_edge_path, areas) == {:ok, %{0 => "Edge"}}
      assert PdfExtractor.extract_words(@off_page_edge_path, areas) == {:ok, %{0 => [word]}}
    end

    test "the box of a table gives its text and the same table" do
      assert {:ok, %{0 => [table]}} = PdfExtractor.extract_tables(@off_page_edge_path)
      assert %{rows: [["A1", "B1"]], left: -10.0} = table
      areas = %{0 => {table.left, table.top, table.right, table.bottom}}

      assert PdfExtractor.extract_text(@off_page_edge_path, areas) == {:ok, %{0 => "A1 B1"}}
      assert PdfExtractor.extract_tables(@off_page_edge_path, areas) == {:ok, %{0 => [table]}}
    end

    test "render_pages/3 renders only the part on the page" do
      assert {:ok, %{0 => png}} =
               PdfExtractor.render_pages(@off_page_edge_path, %{0 => {-10, 152, 190, 192}})

      assert <<_::binary-size(16), 190::32, 40::32, _::binary>> = png
    end

    test "one area larger than its page does not fail the other pages" do
      area = {0, 0, 612, 100}

      assert {:ok, %{0 => _, 1 => [_]}} =
               PdfExtractor.extract_text(@test_file_path, %{0 => area, 1 => [area]})
    end

    test "an area fully outside the page returns an error" do
      for area <- [{700, 0, 800, 10}, {612, 0, 700, 10}, {-20, -20, -10, -10}] do
        assert {:error, %Pythonx.Error{}} =
                 PdfExtractor.extract_text(@off_page_edge_path, %{0 => area})
      end
    end
  end

  describe "ActualText" do
    # The font of this file maps "#" to no text, as the glyphs of some
    # generated statements do; their text is only in the ActualText around them.
    @actual_text_path "priv/fixtures/actual-text.pdf"

    test "extract_text/3 reads characters whose text is only given as ActualText" do
      assert PdfExtractor.extract_text(@actual_text_path) == {:ok, %{0 => "Total: 42\nPaid"}}
    end

    test "extract_words/3 reads them as part of their words" do
      assert {:ok, %{0 => words}} = PdfExtractor.extract_words(@actual_text_path)
      assert Enum.map(words, & &1.text) == ["Total:", "42", "Paid"]
    end

    # Hand-built. On page 0 each line is one case: a span over two glyphs, a
    # span around another tag, a span with a tag inside, an empty ActualText
    # and a span over two lines. Page 1 has a rotated span, page 2 a null
    # ActualText, page 3 a span over two lines that are 11 pt apart.
    # Page 4 has spans that end in a space: in the glyphs, in both the glyphs
    # and the ActualText, and only in the ActualText.
    @actual_text_spans_path "priv/fixtures/actual-text-spans.pdf"

    test "extract_text/3 reads an ActualText that covers several glyphs once" do
      assert PdfExtractor.extract_text(@actual_text_spans_path, 0) ==
               {:ok, %{0 => "office\nhello outer\nhello inner\nPaid\nwrapped"}}
    end

    test "extract_words/3 gives such a word the box of all its glyphs on the line" do
      assert {:ok, %{0 => words, 1 => [rotated]}} = PdfExtractor.extract_words(@actual_text_spans_path, [0, 1])

      assert Enum.map(words, & &1.text) ==
               ["office", "hello", "outer", "hello", "inner", "Paid", "wrapped"]

      [office, outer_hello, _outer, inner_hello, _inner, paid, wrapped] = words
      # The widths of "ofABce", "ABCDEF", "Paid" and "wrap-" in 12 pt Helvetica.
      assert_box(office, 72.0, 110.688)
      assert_box(outer_hello, 72.0, 120.672)
      assert_box(inner_hello, 72.0, 120.672)
      assert_box(paid, 72.0, 96.012)
      assert_box(wrapped, 72.0, 102.0)

      assert_in_delta rotated.bottom - rotated.top, 48.672, 0.001
      assert_in_delta rotated.right - rotated.left, 12.0, 0.001
    end

    test "extract_text/3 keeps the text of the glyphs when the ActualText is null" do
      assert PdfExtractor.extract_text(@actual_text_spans_path, 2) == {:ok, %{2 => "kept"}}
    end

    test "extract_text/3 keeps the order of the words when a span covers two close lines" do
      assert PdfExtractor.extract_text(@actual_text_spans_path, 3) == {:ok, %{3 => "This is wrapped\nup"}}
    end

    test "extract_text/3 keeps the space at the end of a span" do
      assert PdfExtractor.extract_text(@actual_text_spans_path, 4) ==
               {:ok, %{4 => "hello world\nTotal 42\nPaid now"}}
    end

    test "extract_words/3 ends the word at the space glyph at the end of a span" do
      assert {:ok, %{4 => [hello, world, total, number | _]}} = PdfExtractor.extract_words(@actual_text_spans_path, 4)

      assert Enum.map([hello, world, total, number], & &1.text) == ["hello", "world", "Total", "42"]
      # The space is 2.78 wide in 10 pt Helvetica.
      assert_in_delta world.left - hello.right, 2.78, 0.001
      assert_in_delta number.left - total.right, 2.78, 0.001
    end

    defp assert_box(word, left, right) do
      assert_in_delta word.left, left, 0.001
      assert_in_delta word.right, right, 0.001
      assert_in_delta word.bottom - word.top, 12.0, 0.001
    end
  end

  describe "extract_words_from_binary/3" do
    setup do
      [test_file_binary_content: File.read!(@test_file_path)]
    end

    test "extracts the same words as the file based function", %{
      test_file_binary_content: test_file_binary_content
    } do
      assert PdfExtractor.extract_words_from_binary(test_file_binary_content) ==
               PdfExtractor.extract_words(@test_file_path)

      assert PdfExtractor.extract_words_from_binary(test_file_binary_content, 1) ==
               PdfExtractor.extract_words(@test_file_path, 1)
    end

    test "handles different area specifications for different pages", %{
      test_file_binary_content: test_file_binary_content
    } do
      areas = %{
        0 => {0, 0, 300, 200},
        1 => [{0, 0, 300, 400}, {0, 270, 595, 840}]
      }

      assert {:ok, %{0 => page_0, 1 => [[], page_1_bottom]}} =
               PdfExtractor.extract_words_from_binary(test_file_binary_content, areas)

      assert Enum.map(page_0, & &1.text) ==
               ~w(Text Example Bill Projeto de lei para: Elixir Company)

      assert Enum.map(Enum.take(page_1_bottom, -2), & &1.text) == ["Acceptance", "point"]
    end

    test "pages outside the range are just ignored", %{
      test_file_binary_content: test_file_binary_content
    } do
      assert PdfExtractor.extract_words_from_binary(test_file_binary_content, [999]) ==
               {:ok, %{}}
    end

    test "adds the font of each word when font is true", %{
      test_file_binary_content: test_file_binary_content
    } do
      area = %{0 => {0, 0, 300, 200}}

      assert PdfExtractor.extract_words_from_binary(test_file_binary_content, area, font: true) ==
               PdfExtractor.extract_words(@test_file_path, area, font: true)
    end

    test "returns error for invalid binary without crashing the server", %{pid: pid} do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_words_from_binary("not a pdf")
      assert Process.alive?(pid)
    end
  end

  describe "search/4" do
    test "finds text and the box around it" do
      assert {:ok, %{0 => [match]}} = PdfExtractor.search(@test_file_path, "Total", 0)
      assert {:ok, %{0 => words}} = PdfExtractor.extract_words(@test_file_path, 0)
      word = Enum.find(words, &(&1.text == "Total:"))

      assert %{text: "Total", groups: []} = match
      assert {match.left, match.top, match.bottom} == {word.left, word.top, word.bottom}
      assert match.right > match.left and match.right < word.right
      assert Enum.sort(Map.keys(match)) == [:bottom, :groups, :left, :right, :text, :top]
    end

    test "searches every page when no pages are given" do
      assert {:ok, %{0 => [], 1 => matches}} = PdfExtractor.search(@test_file_path, "Seldwyla")
      assert length(matches) == 4
      assert PdfExtractor.search(@test_file_path, "Seldwyla", []) == {:ok, %{0 => [], 1 => matches}}
    end

    test "reads the pattern as plain text by default" do
      assert {:ok, %{0 => [%{text: "(0%)", groups: []}]}} = PdfExtractor.search(@test_file_path, "(0%)", 0)
      assert PdfExtractor.search(@test_file_path, "T.tal", 0) == {:ok, %{0 => []}}
      assert PdfExtractor.search(@test_file_path, "[", 0) == {:ok, %{0 => []}}
    end

    test "reads the pattern as a regular expression with regex: true" do
      assert {:ok, %{0 => [%{text: "0%", groups: ["0%"]}]}} =
               PdfExtractor.search(@test_file_path, "(0%)", 0, regex: true)

      assert {:ok, %{0 => [%{text: "Data: Jun 21", groups: ["Jun", "21"]}]}} =
               PdfExtractor.search(@test_file_path, ~S"Data: (\w+) (\d+)", 0, regex: true)
    end

    test "gives nil for a group that did not take part in the match" do
      assert {:ok, %{0 => [first | _] = matches}} =
               PdfExtractor.search(@test_file_path, "(Trabalho)|(Mais)", 0, regex: true)

      assert first.groups == ["Trabalho", nil]
      assert Enum.map(matches, & &1.groups) == [["Trabalho", nil], [nil, "Mais"]]
    end

    test "ignores case with case_sensitive: false" do
      texts = fn opts ->
        assert {:ok, %{0 => matches}} = PdfExtractor.search(@test_file_path, "total", 0, opts)
        Enum.map(matches, & &1.text)
      end

      assert texts.([]) == ["total"]
      assert texts.(case_sensitive: false) == ["total", "Total"]
      assert texts.(case_sensitive: false, regex: true) == ["total", "Total"]
    end

    test "returns the text and box of one group with :main_group" do
      assert {:ok, %{0 => [whole]}} =
               PdfExtractor.search(@test_file_path, ~S"Total: (\S+ \S+)", 0, regex: true)

      assert {:ok, %{0 => [amount]}} =
               PdfExtractor.search(@test_file_path, ~S"Total: (\S+ \S+)", 0, regex: true, main_group: 1)

      assert {whole.text, amount.text} == {"Total: 1 525,59", "1 525,59"}
      assert amount.groups == ["1 525,59"]
      assert amount.left > whole.left and amount.right == whole.right
    end

    test "returns an error for a group that the pattern does not have", %{pid: pid} do
      assert {:error, %Pythonx.Error{}} =
               PdfExtractor.search(@test_file_path, "Total", 0, regex: true, main_group: 1)

      assert Process.alive?(pid)
    end

    test "returns an error for a pattern that is not a regular expression", %{pid: pid} do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.search(@test_file_path, "[", 0, regex: true)
      assert Process.alive?(pid)
      assert {:ok, %{0 => [_match]}} = PdfExtractor.search(@test_file_path, "Total", 0)
    end

    test "matches the start of each line with the multiline flag in the pattern" do
      texts = fn pattern ->
        assert {:ok, %{0 => matches}} = PdfExtractor.search(@test_file_path, pattern, 0, regex: true)
        Enum.map(matches, & &1.text)
      end

      assert texts.("^Total: .+$") == []
      assert texts.("(?m)^Total: .+$") == ["Total: 1 525,59 €"]
      assert texts.("^Text") == ["Text"]
    end

    test "skips empty matches" do
      assert PdfExtractor.search(@test_file_path, "", 0) == {:ok, %{0 => []}}
      assert PdfExtractor.search(@test_file_path, " ", 0) == {:ok, %{0 => []}}

      assert {:ok, %{0 => matches}} = PdfExtractor.search(@test_file_path, "x*", 0, regex: true)
      assert Enum.map(matches, & &1.text) == ["x", "x", "x"]
    end

    test "matches text with characters outside ASCII" do
      assert {:ok, %{1 => [%{text: "Söhne"} | _]}} = PdfExtractor.search(@test_file_path, "Söhne", 1)
      assert {:ok, %{0 => [%{text: "25,59 €"} | _]}} = PdfExtractor.search(@test_file_path, "25,59 €", 0)
    end

    test "searches only inside the areas" do
      area = {0, 180, 612, 260}
      assert {:ok, %{0 => [in_area]}} = PdfExtractor.search(@test_file_path, "Quantia", %{0 => area})
      assert {:ok, %{0 => [in_page]}} = PdfExtractor.search(@test_file_path, "Quantia", 0)
      assert in_area == in_page

      assert PdfExtractor.search(@test_file_path, "Total", %{0 => area}) == {:ok, %{0 => []}}

      assert PdfExtractor.search(@test_file_path, "Quantia", %{0 => [area, {0, 0, 612, 100}, area]}) ==
               {:ok, %{0 => [[in_area], [], [in_area]]}}
    end

    test "matches text that spans words, with single spaces between them" do
      assert {:ok, %{0 => [match]}} = PdfExtractor.search(@test_file_path, "Elixir Company", 0)
      assert match.text == "Elixir Company"
    end

    test "raises for a pattern that is not a string" do
      for pattern <- [~r/Total/, :total, nil, ~c"Total", <<255>>] do
        assert_raise ArgumentError, "expected the pattern to be a string", fn ->
          PdfExtractor.search(@test_file_path, pattern, 0)
        end
      end
    end

    test "raises for invalid options" do
      for {opts, message} <- [
            {[regex: 1], ~r/expected :regex to be a boolean, got: 1/},
            {[case_sensitive: nil], ~r/expected :case_sensitive to be a boolean, got: nil/},
            {[main_group: -1], ~r/expected :main_group to be an integer of zero or more, got: -1/},
            {[main_group: 1.0], ~r/expected :main_group to be an integer of zero or more, got: 1.0/},
            {[strip: true], ~r/unknown keys \[:strip\]/}
          ] do
        assert_raise ArgumentError, message, fn ->
          PdfExtractor.search(@test_file_path, "Total", 0, opts)
        end
      end
    end

    test "pages outside the range are just ignored" do
      assert PdfExtractor.search(@test_file_path, "Total", [999]) == {:ok, %{}}
    end

    test "returns error for non-existent file" do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.search("non_existent_file.pdf", "Total")
    end

    test "opens an encrypted file with its password" do
      opts = [password: @encrypted_file_unlock]

      assert PdfExtractor.search(@encrypted_file_path, "Total", 0, opts) ==
               PdfExtractor.search(@test_file_path, "Total", 0)

      assert {:error, %Pythonx.Error{}} = PdfExtractor.search(@encrypted_file_path, "Total", 0)
    end
  end

  describe "search_from_binary/4" do
    setup do
      [test_file_binary_content: File.read!(@test_file_path)]
    end

    test "gives the same matches as the file version", %{test_file_binary_content: content} do
      for {pattern, pages, opts} <- [
            {"Seldwyla", [], []},
            {"total", 0, [case_sensitive: false]},
            {~S"Total: (\S+ \S+)", %{0 => [{0, 300, 612, 400}]}, [regex: true, main_group: 1]}
          ] do
        assert {:ok, by_page} = PdfExtractor.search_from_binary(content, pattern, pages, opts)
        assert by_page != %{}
        assert PdfExtractor.search(@test_file_path, pattern, pages, opts) == {:ok, by_page}
      end
    end

    test "returns error for a binary that is not a PDF" do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.search_from_binary("not a pdf", "Total")
    end
  end

  describe "extract_text_lines/3" do
    test "returns each line of text with its box" do
      assert {:ok, %{0 => [first, second | _] = lines}} = PdfExtractor.extract_text_lines(@test_file_path, 0)

      assert first == %{
               text: "Text Example Bill FATURA",
               left: 48.0,
               top: 26.64224999999999,
               right: 575.06971875,
               bottom: 55.52025000000003
             }

      assert second.text == "# 2025010002"
      assert length(lines) == 12
    end

    test "has the same lines as extract_text/3" do
      assert {:ok, lines} = PdfExtractor.extract_text_lines(@test_file_path)
      assert Map.keys(lines) == [0, 1]

      for {page, text} <- @test_file_content do
        assert Enum.map_join(lines[page], "\n", & &1.text) == text
      end
    end

    test "keeps the gaps inside a line with layout: true" do
      assert {:ok, %{0 => [first | _]}} = PdfExtractor.extract_text_lines(@test_file_path, 0, layout: true)
      assert first.text == "Text Example Bill                                        FATURA"
      assert {first.left, first.right} == {48.0, 575.06971875}
    end

    test "keeps the spaces around a line with strip: false" do
      assert {:ok, %{0 => [first | _]}} =
               PdfExtractor.extract_text_lines(@test_file_path, 0, layout: true, strip: false)

      assert first.text ==
               "       Text Example Bill                                        FATURA              "

      assert {first.left, first.right} == {48.0, 575.06971875}
    end

    test "returns the lines inside each area" do
      area = {0, 180, 612, 260}
      assert {:ok, %{0 => lines}} = PdfExtractor.extract_text_lines(@test_file_path, %{0 => area})

      assert Enum.map(lines, & &1.text) == [
               "Item Quantidade Avaliar Quantia",
               "Trabalho 1 1 500,00 € 1 500,00 €",
               "Mais trabalho 1 25,59 € 25,59 €"
             ]

      assert PdfExtractor.extract_text_lines(@test_file_path, %{0 => [area, {0, 700, 612, 792}]}) ==
               {:ok, %{0 => [lines, []]}}
    end

    test "raises for invalid options" do
      for {opts, message} <- [
            {[layout: 1], ~r/expected :layout to be a boolean, got: 1/},
            {[strip: "no"], ~r/expected :strip to be a boolean, got: "no"/},
            {[regex: true], ~r/unknown keys \[:regex\]/}
          ] do
        assert_raise ArgumentError, message, fn ->
          PdfExtractor.extract_text_lines(@test_file_path, 0, opts)
        end
      end
    end

    test "pages outside the range are just ignored" do
      assert PdfExtractor.extract_text_lines(@test_file_path, [999]) == {:ok, %{}}
    end

    test "returns error for invalid pages without crashing the server", %{pid: pid} do
      assert {:error, %FunctionClauseError{}} = PdfExtractor.extract_text_lines(@test_file_path, "0")
      assert Process.alive?(pid)
    end
  end

  describe "extract_text_lines_from_binary/3" do
    test "gives the same lines as the file version" do
      content = File.read!(@test_file_path)

      for {pages, opts} <- [{[], []}, {0, [layout: true, strip: false]}, {%{0 => {0, 180, 612, 260}}, []}] do
        assert {:ok, by_page} = PdfExtractor.extract_text_lines_from_binary(content, pages, opts)
        assert PdfExtractor.extract_text_lines(@test_file_path, pages, opts) == {:ok, by_page}
      end
    end
  end

  describe "word options" do
    @item_area %{0 => {0, 215, 612, 235}}
    @two_items_area %{0 => {0, 215, 612, 255}}
    @item_words ["Trabalho", "1", "1", "500,00", "€", "1", "500,00", "€"]
    @letters ["T", "r", "a", "b", "a", "l", "h", "o", "1", "1", "5", "0", "0", ",", "0", "0", "€"]

    # A page with two ligatures, a line that runs up the page, and a line in red with a blue outline
    # that turns black.
    @styles_content """
    BT /F1 12 Tf 72 700 Td (\\256nd a \\257ag) Tj ET
    BT /F1 12 Tf 0 1 -1 0 300 400 Tm (Up the side) Tj ET
    1 0 0 rg 0 0 1 RG BT /F1 12 Tf 72 600 Td (Red) Tj 0 g ( black) Tj ET
    """

    defp word_texts(file, pages, opts) do
      assert {:ok, %{0 => words}} = PdfExtractor.extract_words(file, pages, opts)
      Enum.map(words, & &1.text)
    end

    defp styles_pdf, do: build_pdf(@styles_content, font: true)

    defp styles_words(opts) do
      assert {:ok, %{0 => words}} = PdfExtractor.extract_words_from_binary(styles_pdf(), 0, opts)
      words
    end

    test "the tolerances set how close the characters of a word are" do
      assert word_texts(@test_file_path, @item_area, []) == @item_words
      assert word_texts(@test_file_path, @item_area, x_tolerance: 3, y_tolerance: 3) == @item_words
      assert word_texts(@test_file_path, @item_area, x_tolerance: nil) == @item_words

      assert word_texts(@test_file_path, @item_area, x_tolerance: 0) == @letters ++ Enum.drop(@letters, 9)

      assert word_texts(@test_file_path, @item_area, x_tolerance: 80) ==
               ["Trabalho", "11", "500,00", "€1", "500,00", "€"]

      # A ratio is times the size of the font, and replaces the tolerance in points.
      assert word_texts(@test_file_path, @item_area, x_tolerance_ratio: 0, x_tolerance: 80) ==
               word_texts(@test_file_path, @item_area, x_tolerance: 0)

      assert word_texts(@test_file_path, @item_area, x_tolerance_ratio: 10) ==
               ["Trabalho", "11", "500,00", "€1", "500,00", "€"]
    end

    test "the y tolerances set how close the lines of text are" do
      two_lines = "Trabalho 1 1 500,00 € 1 500,00 €\nMais trabalho 1 25,59 € 25,59 €"

      assert PdfExtractor.extract_text(@test_file_path, @two_items_area) == {:ok, %{0 => two_lines}}

      assert PdfExtractor.extract_text(@test_file_path, @two_items_area, y_tolerance_ratio: 0.1) ==
               {:ok, %{0 => two_lines}}

      for opts <- [[y_tolerance: 20], [y_tolerance_ratio: 3, y_tolerance: 20]] do
        assert {:ok, %{0 => one_line}} = PdfExtractor.extract_text(@test_file_path, @two_items_area, opts)
        refute one_line =~ "\n"
      end
    end

    test "keep_blank_chars keeps the spaces that the PDF draws inside words" do
      assert word_texts(@test_file_path, @item_area, keep_blank_chars: true) ==
               ["Trabalho", "1", "1 500,00 €", "1 500,00 €"]

      assert word_texts(@test_file_path, @item_area, keep_blank_chars: false) == @item_words
    end

    test "split_at_punctuation makes a word of each punctuation mark" do
      split = ["Trabalho", "1", "1", "500", ",", "00", "€", "1", "500", ",", "00", "€"]

      assert word_texts(@test_file_path, @item_area, split_at_punctuation: true) == split
      assert word_texts(@test_file_path, @item_area, split_at_punctuation: ",") == split
      assert word_texts(@test_file_path, @item_area, split_at_punctuation: "€0") != split
      assert word_texts(@test_file_path, @item_area, split_at_punctuation: ".") == @item_words
      assert word_texts(@test_file_path, @item_area, split_at_punctuation: false) == @item_words
      assert "€" in word_texts(@test_file_path, @item_area, split_at_punctuation: "€")
    end

    test "the directions set the order of lines and of characters" do
      assert word_texts(@test_file_path, @item_area, char_dir: :rtl) ==
               ["€", "00,005", "1", "€", "00,005", "1", "1", "ohlabarT"]

      assert word_texts(@test_file_path, @item_area, line_dir: :btt, char_dir: :ltr) == @item_words
      assert "lh" in word_texts(@test_file_path, @item_area, line_dir: :ltr, char_dir: :ttb)
    end

    test "returns an error for a line and a character direction on the same axis", %{pid: pid} do
      for opts <- [[line_dir: :ltr], [char_dir: :btt], [line_dir_rotated: :btt, char_dir_rotated: :ttb]] do
        assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_words(@test_file_path, @item_area, opts)
        assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_text(@test_file_path, @item_area, opts)
      end

      assert Process.alive?(pid)
    end

    test "the rotated directions set how to read text that is not upright" do
      texts = fn opts -> Enum.map(styles_words(opts), & &1.text) end

      assert texts.([]) == ["find", "a", "flag", "edis", "eht", "pU", "Red", "black"]
      assert texts.(char_dir_rotated: :ttb) == texts.([])

      assert texts.(char_dir_rotated: :btt) == ["find", "a", "flag", "Up", "the", "side", "Red", "black"]

      assert texts.(char_dir_rotated: :btt, line_dir_rotated: :rtl) ==
               texts.(char_dir_rotated: :btt)
    end

    test "expand_ligatures turns a ligature into its letters" do
      texts = fn opts -> Enum.map(styles_words(opts), & &1.text) end

      assert ["find", "a", "flag" | _] = texts.(expand_ligatures: true)
      assert ["ﬁnd", "a", "ﬂag" | _] = texts.(expand_ligatures: false)

      assert {:ok, %{0 => "ﬁnd a ﬂag" <> _}} =
               PdfExtractor.extract_text_from_binary(styles_pdf(), 0, expand_ligatures: false)
    end

    test "use_text_flow reads the characters in the order of the PDF" do
      assert word_texts(@test_file_path, @item_area, use_text_flow: true) == @item_words
      assert word_texts(@test_file_path, @item_area, use_text_flow: false) == @item_words

      # The PDF draws the line on top after the one below it.
      content = "BT /F1 12 Tf 72 600 Td (second) Tj ET BT /F1 12 Tf 72 700 Td (first) Tj ET"
      pdf = build_pdf(content, font: true)

      assert PdfExtractor.extract_text_from_binary(pdf, 0) == {:ok, %{0 => "first\nsecond"}}

      assert PdfExtractor.extract_text_from_binary(pdf, 0, use_text_flow: true) ==
               {:ok, %{0 => "second\nfirst"}}
    end

    test "color: true adds the fill and stroke colors of each word" do
      assert [find, _a, _flag, _edis, _eht, _up, red, black] = styles_words(color: true)

      assert {find.fill_color, find.stroke_color} == {[0.0], [0.0]}
      assert {red.text, red.fill_color, red.stroke_color} == {"Red", [1.0, 0.0, 0.0], [0.0, 0.0, 1.0]}
      assert {black.text, black.fill_color, black.stroke_color} == {"black", [0.0], [0.0, 0.0, 1.0]}

      assert Enum.sort(Map.keys(red)) == [:bottom, :fill_color, :left, :right, :stroke_color, :text, :top]
    end

    test "color: true splits a word where its color changes" do
      content = "BT /F1 12 Tf 72 700 Td 1 0 0 rg (Red) Tj 0 0 1 rg (Blue) Tj ET"
      pdf = build_pdf(content, font: true)

      assert {:ok, %{0 => [%{text: "RedBlue"}]}} = PdfExtractor.extract_words_from_binary(pdf, 0)

      assert {:ok, %{0 => [red, blue]}} = PdfExtractor.extract_words_from_binary(pdf, 0, color: true)
      assert {red.text, red.fill_color} == {"Red", [1.0, 0.0, 0.0]}
      assert {blue.text, blue.fill_color} == {"Blue", [0.0, 0.0, 1.0]}
    end

    test "color: true gives nil for a color that is not a list of numbers" do
      content = "/Pattern cs /P1 scn BT /F1 12 Tf 72 700 Td (Hatched) Tj ET"
      pdf = build_pdf(content, font: true)

      assert {:ok, %{0 => [word]}} = PdfExtractor.extract_words_from_binary(pdf, 0, color: true)
      assert {word.text, word.fill_color, word.stroke_color} == {"Hatched", nil, [0.0]}
    end

    test "direction: true adds whether each word is upright and the way it reads" do
      assert [find, _a, _flag, edis | _] = styles_words(direction: true)

      assert {find.upright, find.direction} == {true, :ltr}
      assert {edis.upright, edis.direction} == {false, :ttb}

      assert [_, _, _, up | _] = styles_words(direction: true, char_dir_rotated: :btt)
      assert {up.text, up.upright, up.direction} == {"Up", false, :btt}

      assert Enum.sort(Map.keys(find)) == [:bottom, :direction, :left, :right, :text, :top, :upright]
    end

    test "font, color and direction work together" do
      assert {:ok, %{0 => [word | _]}} =
               PdfExtractor.extract_words(@test_file_path, @item_area, font: true, color: true, direction: true)

      assert word == %{
               text: "Trabalho",
               left: 44.25,
               right: 85.3381875,
               top: 221.64225,
               bottom: 231.39225,
               font_name: "NimbusSans-Bold",
               font_size: 9.75,
               fill_color: [0.2, 0.2, 0.2],
               stroke_color: [0.2, 0.2, 0.2],
               upright: true,
               direction: :ltr
             }

      assert {:ok, %{0 => [with_font | _]}} =
               PdfExtractor.extract_words(@test_file_path, @item_area, font: true, direction: true)

      assert with_font == Map.drop(word, [:fill_color, :stroke_color])
    end

    test "word options apply together with font: true" do
      assert {:ok, %{0 => words}} =
               PdfExtractor.extract_words(@test_file_path, @item_area, font: true, keep_blank_chars: true)

      assert Enum.map(words, &{&1.text, &1.font_name}) == [
               {"Trabalho", "NimbusSans-Bold"},
               {"1", "NimbusSans-Regular"},
               {"1 500,00 €", "NimbusSans-Regular"},
               {"1 500,00 €", "NimbusSans-Regular"}
             ]
    end

    test "the binary version takes the same options" do
      content = File.read!(@test_file_path)
      opts = [split_at_punctuation: ",", keep_blank_chars: true, color: true, direction: true]

      assert {:ok, words} = PdfExtractor.extract_words_from_binary(content, @item_area, opts)
      assert PdfExtractor.extract_words(@test_file_path, @item_area, opts) == {:ok, words}
    end

    test "raises for invalid values" do
      for {opts, message} <- [
            {[x_tolerance: -1], ~r/expected :x_tolerance to be a number of zero or more, got: -1/},
            {[y_tolerance: "3"], ~r/expected :y_tolerance to be a number of zero or more, got: "3"/},
            {[x_tolerance_ratio: -0.1], ~r/expected :x_tolerance_ratio to be a number of zero or more/},
            {[y_tolerance_ratio: :auto], ~r/expected :y_tolerance_ratio to be a number of zero or more/},
            {[keep_blank_chars: 1], ~r/expected :keep_blank_chars to be a boolean, got: 1/},
            {[use_text_flow: "yes"], ~r/expected :use_text_flow to be a boolean/},
            {[expand_ligatures: 0], ~r/expected :expand_ligatures to be a boolean/},
            {[line_dir: :up], ~r/expected :line_dir to be one of \[:ttb, :btt, :ltr, :rtl\], got: :up/},
            {[char_dir: "rtl"], ~r/expected :char_dir to be one of/},
            {[line_dir_rotated: :down], ~r/expected :line_dir_rotated to be one of/},
            {[char_dir_rotated: 1], ~r/expected :char_dir_rotated to be one of/},
            {[split_at_punctuation: :all], ~r/expected :split_at_punctuation to be a boolean or a string, got: :all/},
            {[split_at_punctuation: <<255>>], ~r/expected :split_at_punctuation to be a boolean or a string/}
          ],
          function <- [:extract_words, :extract_text, :extract_text_lines] do
        assert_raise ArgumentError, message, fn ->
          apply(PdfExtractor, function, [@test_file_path, 0, opts])
        end
      end

      for {opts, message} <- [
            {[color: nil], ~r/expected :color to be a boolean, got: nil/},
            {[direction: :ltr], ~r/expected :direction to be a boolean, got: :ltr/},
            {[layout: true], ~r/unknown keys \[:layout\]/},
            {[x_density: 7], ~r/unknown keys \[:x_density\]/}
          ] do
        assert_raise ArgumentError, message, fn -> PdfExtractor.extract_words(@test_file_path, 0, opts) end
      end
    end
  end

  describe "layout options" do
    @items_layout "      Trabalho                                     1          1 500,00 € 1 500,00 € \n      Mais trabalho                                1            25,59 €   25,59 €   "

    defp items_text(opts) do
      assert {:ok, %{0 => text}} = PdfExtractor.extract_text(@test_file_path, %{0 => {0, 215, 612, 255}}, opts)
      text
    end

    test "the render directions set the order of the lines and characters of the text" do
      assert items_text(line_dir_render: :btt) ==
               "Mais trabalho 1 25,59 € 25,59 €\nTrabalho 1 1 500,00 € 1 500,00 €"

      assert items_text(char_dir_render: :rtl) ==
               "€ 00,005 1 € 00,005 1 1 ohlabarT\n€ 95,52 € 95,52 1 ohlabart siaM"

      assert String.starts_with?(items_text(line_dir_render: :ltr, char_dir_render: :ttb), "TM\nra\nai")
    end

    test "the densities set how many points make a character and a line" do
      assert items_text(layout: true) == String.duplicate(" ", 84) <> "\n" <> @items_layout

      assert items_text(layout: true, x_density: 20) ==
               String.duplicate(" ", 31) <>
                 "\n  Trabalho         1  1 500,00 € 1 500,00 €\n  Mais trabalho    1   25,59 € 25,59 €"

      assert length(String.split(items_text(layout: true, y_density: 4), "\n")) == 9
      assert items_text(layout: true, x_density: 7.25, y_density: 13) == items_text(layout: true)
    end

    test "the shifts move the start of the text" do
      assert items_text(layout: true, x_shift: 40) =~ "\n Trabalho  "
      assert length(String.split(items_text(layout: true, y_shift: -26), "\n")) == 5
      assert items_text(layout: true, x_shift: 0, y_shift: 0) == items_text(layout: true)
    end

    test "the layout sizes set the width and height of the text" do
      assert [first, _, _] = String.split(items_text(layout: true, layout_width_chars: 40), "\n")
      assert first == String.duplicate(" ", 40)

      assert [first, _, _] = String.split(items_text(layout: true, layout_width: 100), "\n")
      assert first == String.duplicate(" ", 14)

      # pdfplumber adds blank lines up to the height, give or take one.
      assert length(String.split(items_text(layout: true), "\n")) == 3
      assert length(String.split(items_text(layout: true, layout_height_chars: 6), "\n")) == 5
      assert length(String.split(items_text(layout: true, layout_height: 130), "\n")) == 9
    end

    test "the options change nothing without layout: true" do
      plain = items_text([])

      for opts <- [[x_density: 20], [y_density: 4], [x_shift: 40], [y_shift: -26], [layout_width_chars: 40]] do
        assert items_text(opts) == plain
      end
    end

    test "raises for a layout size given in both points and characters" do
      assert_raise ArgumentError, ":layout_width and :layout_width_chars cannot be given together", fn ->
        PdfExtractor.extract_text(@test_file_path, 0, layout_width: 100, layout_width_chars: 10)
      end

      assert_raise ArgumentError, ":layout_height and :layout_height_chars cannot be given together", fn ->
        PdfExtractor.extract_text_lines(@test_file_path, 0, layout_height: 100, layout_height_chars: 10)
      end
    end

    test "raises for invalid values" do
      for {opts, message} <- [
            {[x_density: 0], ~r/expected :x_density to be a positive number, got: 0/},
            {[y_density: -13], ~r/expected :y_density to be a positive number/},
            {[x_shift: "1"], ~r/expected :x_shift to be a number, got: "1"/},
            {[y_shift: nil, y_shift: :up], ~r/duplicate keys \[:y_shift\]/},
            {[layout_width: -1], ~r/expected :layout_width to be a number of zero or more/},
            {[layout_height: "a"], ~r/expected :layout_height to be a number of zero or more/},
            {[layout_width_chars: 1.5], ~r/expected :layout_width_chars to be an integer of zero or more/},
            {[layout_height_chars: -1], ~r/expected :layout_height_chars to be an integer of zero or more/},
            {[line_dir_render: :up], ~r/expected :line_dir_render to be one of/},
            {[char_dir_render: "rtl"], ~r/expected :char_dir_render to be one of/}
          ],
          function <- [&PdfExtractor.extract_text/3, &PdfExtractor.extract_text_lines/3] do
        assert_raise ArgumentError, message, fn -> function.(@test_file_path, 0, opts) end
      end
    end

    test "search/4 takes the word and layout options" do
      assert {:ok, %{0 => [match]}} =
               PdfExtractor.search(@test_file_path, ~S"Subtotal:\s+1", 0, regex: true, layout: true)

      assert match.text == "Subtotal:     1"

      assert {:ok, %{0 => [%{text: "T r a b"}]}} = PdfExtractor.search(@test_file_path, "T r a b", 0, x_tolerance: 0)
      assert PdfExtractor.search(@test_file_path, "T r a b", 0) == {:ok, %{0 => []}}

      assert {:ok, %{0 => [_first, _second]}} =
               PdfExtractor.search_from_binary(File.read!(@test_file_path), "500 , 00", %{0 => {0, 215, 612, 235}},
                 split_at_punctuation: ","
               )

      assert_raise ArgumentError, ~r/expected :x_density to be a positive number/, fn ->
        PdfExtractor.search(@test_file_path, "Total", 0, x_density: 0)
      end
    end

    test "extract_text_lines/3 takes the word and layout options" do
      assert {:ok, %{0 => [line]}} =
               PdfExtractor.extract_text_lines(@test_file_path, %{0 => {0, 215, 612, 235}},
                 keep_blank_chars: true,
                 split_at_punctuation: ","
               )

      assert line.text == "Trabalho 1 1 500 , 00 € 1 500 , 00 €"

      assert {:ok, %{0 => [wide]}} =
               PdfExtractor.extract_text_lines_from_binary(File.read!(@test_file_path), %{0 => {0, 215, 612, 235}},
                 layout: true,
                 x_density: 20
               )

      assert wide.text == "Trabalho         1  1 500,00 € 1 500,00 €"
    end

    test "the binary version of extract_text takes the same options" do
      content = File.read!(@test_file_path)
      opts = [layout: true, x_density: 20, y_density: 4, char_dir_render: :rtl, split_at_punctuation: true]

      assert {:ok, text} = PdfExtractor.extract_text_from_binary(content, 0, opts)
      assert PdfExtractor.extract_text(@test_file_path, 0, opts) == {:ok, text}
    end
  end

  describe "extract_annotations/3" do
    # Built by hand: two pages. The first has three links (two with a URI, one to the next
    # page), a note and a highlight. The second has one link.
    @annotations_path "priv/fixtures/annotations.pdf"
    @docs_link %{
      subtype: "Link",
      uri: "https://hexdocs.pm/pdf_extractor",
      title: nil,
      contents: nil,
      left: 70.0,
      top: 80.0,
      right: 152.0,
      bottom: 96.0
    }

    test "returns every annotation of a page with its box" do
      assert {:ok, %{0 => annotations}} = PdfExtractor.extract_annotations(@annotations_path, 0)

      assert Enum.map(annotations, &{&1.subtype, &1.uri}) == [
               {"Link", "https://hexdocs.pm/pdf_extractor"},
               {"Link", "mailto:hello@example.com"},
               {"Link", nil},
               {"Text", nil},
               {"Highlight", nil}
             ]

      assert hd(annotations) == @docs_link
    end

    test "reads titles and contents in the encodings that PDF text uses" do
      assert {:ok, %{0 => [_, _, _, note, highlight]}} =
               PdfExtractor.extract_annotations(@annotations_path, 0)

      # The title is in PDFDocEncoding and the contents in UTF-16.
      assert {note.title, note.contents} == {"José", "Check the total: 25,59 €"}
      assert {note.left, note.top, note.right, note.bottom} == {300.0, 76.0, 320.0, 96.0}
      assert {highlight.title, highlight.contents} == {"Ana", "Start here"}
    end

    test "returns the annotations of every page when no pages are given" do
      assert {:ok, %{0 => first, 1 => [second]}} = PdfExtractor.extract_annotations(@annotations_path)
      assert length(first) == 5
      assert second.uri == "https://github.com/nelsonmestevao/pdf_extractor"
      assert PdfExtractor.extract_annotations(@annotations_path, [1]) == {:ok, %{1 => [second]}}
    end

    test "returns an empty list for a page without annotations" do
      assert PdfExtractor.extract_annotations(@test_file_path) == {:ok, %{0 => [], 1 => []}}
    end

    test "returns the annotations that are fully inside each area" do
      assert PdfExtractor.extract_annotations(@annotations_path, %{0 => {60, 70, 160, 100}}) ==
               {:ok,
                %{0 => [@docs_link, %{@docs_link | subtype: "Highlight", uri: nil, title: "Ana", contents: "Start here"}]}}

      # The first box cuts through the link, so the link is left out.
      assert PdfExtractor.extract_annotations(@annotations_path, %{0 => [{100, 70, 160, 100}, {290, 70, 330, 100}]}) ==
               {:ok,
                %{
                  0 => [
                    [],
                    [
                      %{
                        subtype: "Text",
                        uri: nil,
                        title: "José",
                        contents: "Check the total: 25,59 €",
                        left: 300.0,
                        top: 76.0,
                        right: 320.0,
                        bottom: 96.0
                      }
                    ]
                  ]
                }}
    end

    test "reads text in UTF-8, with or without a mark at the start" do
      annots =
        "<</Subtype /Text /Rect [10 10 20 20] /T (Zo\\303\\253) /Contents (\\357\\273\\277caf\\303\\251)>>" <>
          "<</Subtype /Text /Rect [10 10 20 20] /T <FFFE4100E900> /Contents (Ren\\351e)>>" <>
          "<</Rect [30 10 20 40]>>"

      pdf = build_pdf("", annots: annots)

      assert {:ok, %{0 => [utf8, utf16, bare]}} = PdfExtractor.extract_annotations_from_binary(pdf, 0)
      assert {utf8.title, utf8.contents} == {"Zoë", "café"}
      # Little-endian UTF-16, and PDFDocEncoding that pdfplumber cannot read as UTF-8 or UTF-16.
      assert {utf16.title, utf16.contents} == {"Aé", "Renée"}

      assert bare == %{
               subtype: nil,
               uri: nil,
               title: nil,
               contents: nil,
               left: 20.0,
               top: 752.0,
               right: 30.0,
               bottom: 782.0
             }
    end

    test "pages outside the range are just ignored" do
      assert PdfExtractor.extract_annotations(@annotations_path, [999]) == {:ok, %{}}
    end

    test "returns error for non-existent file" do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_annotations("non_existent_file.pdf")
    end

    test "returns error for invalid pages without crashing the server", %{pid: pid} do
      assert {:error, %FunctionClauseError{}} = PdfExtractor.extract_annotations(@annotations_path, "0")
      assert Process.alive?(pid)
    end

    test "raises for unknown options" do
      assert_raise ArgumentError, ~r/unknown keys \[:layout\]/, fn ->
        PdfExtractor.extract_annotations(@annotations_path, 0, layout: true)
      end
    end
  end

  describe "extract_hyperlinks/3" do
    test "returns only the annotations that link to a URI" do
      assert {:ok, %{0 => [docs, mail], 1 => [source]}} = PdfExtractor.extract_hyperlinks(@annotations_path)

      assert docs == @docs_link
      assert mail.uri == "mailto:hello@example.com"
      assert source.uri == "https://github.com/nelsonmestevao/pdf_extractor"
    end

    test "the box of a link holds the text of the link" do
      assert {:ok, %{0 => links}} = PdfExtractor.extract_hyperlinks(@annotations_path, 0)
      areas = Enum.map(links, &{&1.left, &1.top, &1.right, &1.bottom})

      assert PdfExtractor.extract_text(@annotations_path, %{0 => areas}) ==
               {:ok, %{0 => ["Read the docs", "Write to us"]}}
    end

    test "returns the links inside each area" do
      assert PdfExtractor.extract_hyperlinks(@annotations_path, %{0 => [{60, 70, 160, 100}, {0, 130, 612, 792}]}) ==
               {:ok, %{0 => [[@docs_link], []]}}
    end

    test "returns an empty list for a page without links" do
      assert PdfExtractor.extract_hyperlinks(@test_file_path, 0) == {:ok, %{0 => []}}
    end
  end

  describe "annotations from a binary" do
    test "give the same results as from a file" do
      content = File.read!(@annotations_path)

      for pages <- [[], 1, %{0 => [{60, 70, 160, 100}]}] do
        assert {:ok, annotations} = PdfExtractor.extract_annotations_from_binary(content, pages)
        assert PdfExtractor.extract_annotations(@annotations_path, pages) == {:ok, annotations}

        assert {:ok, links} = PdfExtractor.extract_hyperlinks_from_binary(content, pages)
        assert PdfExtractor.extract_hyperlinks(@annotations_path, pages) == {:ok, links}
      end
    end
  end

  describe "extract_tables/3" do
    @header_table %{
      rows: [["Item", "Quantidade", "Avaliar", "Quantia"]],
      left: 29.25,
      top: 190.5,
      right: 582.75,
      bottom: 211.5
    }

    test "extracts the tables of all pages when no page numbers specified" do
      assert PdfExtractor.extract_tables(@test_file_path) ==
               {:ok, %{0 => [@header_table], 1 => []}}

      assert PdfExtractor.extract_tables(@test_file_path, []) ==
               {:ok, %{0 => [@header_table], 1 => []}}
    end

    test "extracts tables from single page when integer provided" do
      assert PdfExtractor.extract_tables(@test_file_path, 0) == {:ok, %{0 => [@header_table]}}
      assert PdfExtractor.extract_tables(@test_file_path, 1) == {:ok, %{1 => []}}
    end

    test "handles different area specifications for different pages" do
      areas = %{0 => {0, 180, 595, 260}, 1 => [{0, 0, 300, 400}]}

      assert PdfExtractor.extract_tables(@test_file_path, areas) ==
               {:ok, %{0 => [@header_table], 1 => [[]]}}
    end

    test "finds tables without drawn lines from the alignment of the words" do
      assert {:ok, %{0 => [table]}} =
               PdfExtractor.extract_tables(@test_file_path, 0,
                 vertical_strategy: :text,
                 horizontal_strategy: :text
               )

      assert length(table.rows) == 23
      assert Enum.all?(table.rows, &(length(&1) == 6))
      assert List.last(table.rows) == ["", "", "Total:", "", "1 5", "25,59 €"]

      assert {table.left, table.top, table.right, table.bottom} ==
               {44.25, 27.20625000000001, 568.0695, 356.64225}
    end

    test "returns nil for cells without text" do
      assert {:ok, %{0 => [%{rows: [first_row | _]}]}} =
               PdfExtractor.extract_tables(@test_file_path, 0,
                 vertical_strategy: :text,
                 horizontal_strategy: :lines
               )

      assert first_row == [nil, nil, "devedor:", "", "1 52", "5,59 €"]
    end

    @items_rows [
      ["Item", "Quantidade", "Avaliar", "Quantia"],
      ["Trabalho", "1", "1 500,00 €", "1 500,00 €"],
      ["Mais trabalho", "1", "25,59 €", "25,59 €"]
    ]
    @column_lines [29.25, 357.75, 432.75, 507.75, 582.75]
    @row_lines [190.5, 211.5, 235, 252]
    @items_area %{0 => {0, 180, 612, 260}}

    test "builds the table from explicit lines" do
      assert PdfExtractor.extract_tables(@test_file_path, 0,
               vertical_strategy: :explicit,
               horizontal_strategy: :explicit,
               explicit_vertical_lines: @column_lines,
               explicit_horizontal_lines: @row_lines
             ) ==
               {:ok, %{0 => [%{rows: @items_rows, left: 29.25, top: 190.5, right: 582.75, bottom: 252.0}]}}
    end

    test "adds explicit lines to the ones another strategy finds" do
      assert {:ok, %{0 => [_balance, table]}} =
               PdfExtractor.extract_tables(@test_file_path, 0,
                 explicit_vertical_lines: [29.25, 582.75],
                 explicit_horizontal_lines: [235, 252]
               )

      assert table.rows == [
               ["Item", "Quantidade", "Avaliar", "Quantia"],
               ["Trabalho 1 1 500,00 € 1 500,00 €", nil, nil, nil],
               ["Mais trabalho 1 25,59 € 25,59 €", nil, nil, nil]
             ]
    end

    test "raises when an explicit strategy has fewer than two lines" do
      message = ~r/expected :explicit_vertical_lines to have two or more positions/

      assert_raise ArgumentError, message, fn ->
        PdfExtractor.extract_tables(@test_file_path, 0, vertical_strategy: :explicit)
      end

      assert_raise ArgumentError, message, fn ->
        PdfExtractor.extract_tables(@test_file_path, 0,
          vertical_strategy: :explicit,
          explicit_vertical_lines: [100]
        )
      end

      assert_raise ArgumentError, ~r/expected :explicit_horizontal_lines to have two or more/, fn ->
        PdfExtractor.extract_tables(@test_file_path, 0, horizontal_strategy: :explicit)
      end
    end

    test "raises for explicit lines that are not a list of numbers" do
      for lines <- [100, ["100", "200"], {100, 200}] do
        assert_raise ArgumentError, ~r/expected :explicit_vertical_lines to be a list of numbers, got:/, fn ->
          PdfExtractor.extract_tables(@test_file_path, 0, explicit_vertical_lines: lines)
        end
      end
    end

    test "tolerances and minimum lengths change the tables found from lines" do
      middle = [%{rows: [["Quantidade", "Avaliar"]], left: 357.75, top: 190.5, right: 507.75, bottom: 211.5}]

      for {opts, tables} <- [
            {[edge_min_length: 30], []},
            {[edge_min_length_prefilter: 30], []},
            {[snap_tolerance: 30], []},
            {[snap_x_tolerance: 80], []},
            {[snap_y_tolerance: 30], []},
            {[snap_tolerance: 0], [@header_table]},
            {[join_tolerance: 0, join_x_tolerance: 0.5, join_y_tolerance: 0], [@header_table]},
            {[intersection_tolerance: 0], middle},
            {[intersection_x_tolerance: 0], middle},
            {[intersection_y_tolerance: 0], middle}
          ] do
        assert {opts, PdfExtractor.extract_tables(@test_file_path, 0, opts)} == {opts, {:ok, %{0 => tables}}}
      end
    end

    test "word counts and text tolerances change the tables found from text" do
      strategies = [vertical_strategy: :text, horizontal_strategy: :text]

      rows = fn opts ->
        assert {:ok, %{0 => tables}} = PdfExtractor.extract_tables(@test_file_path, @items_area, strategies ++ opts)
        Enum.map(tables, & &1.rows)
      end

      assert [[["Item", "Quantidade", "Avaliar", "Quantia"] | _]] = rows.([])
      assert rows.(min_words_vertical: 4) == []
      assert [[["Item", "Quantidade", "", "Avaliar", "", "Quantia"] | _]] = rows.(min_words_vertical: 1)
      assert [[["Trabalho" | _], _, ["Mais trabalho" | _]]] = rows.(min_words_horizontal: 5)
      assert [[["I t e m" | _] | _]] = rows.(text_x_tolerance: 0)
      assert rows.(text_y_tolerance: 20) == []
    end

    test "the default value of every setting gives the default result" do
      defaults = [
        vertical_strategy: :lines,
        horizontal_strategy: :lines,
        explicit_vertical_lines: [],
        explicit_horizontal_lines: [],
        snap_tolerance: 3,
        snap_x_tolerance: 3,
        snap_y_tolerance: 3,
        join_tolerance: 3,
        join_x_tolerance: 3,
        join_y_tolerance: 3,
        edge_min_length: 3,
        edge_min_length_prefilter: 1,
        min_words_vertical: 3,
        min_words_horizontal: 1,
        intersection_tolerance: 3,
        intersection_x_tolerance: 3,
        intersection_y_tolerance: 3,
        text_x_tolerance: 3,
        text_y_tolerance: 3,
        cells: false
      ]

      assert PdfExtractor.extract_tables(@test_file_path, 0, defaults) == {:ok, %{0 => [@header_table]}}

      unset =
        Enum.map(defaults -- [vertical_strategy: :lines, horizontal_strategy: :lines, cells: false], fn {key, _} ->
          {key, nil}
        end)

      assert PdfExtractor.extract_tables(@test_file_path, 0, unset) == {:ok, %{0 => [@header_table]}}
    end

    test "raises for a setting that is not a number or is negative" do
      for key <- [:snap_tolerance, :join_y_tolerance, :edge_min_length, :intersection_x_tolerance, :text_x_tolerance],
          value <- [-1, "3", true] do
        assert_raise ArgumentError, ~r/expected #{inspect(key)} to be a number of zero or more, got:/, fn ->
          PdfExtractor.extract_tables(@test_file_path, 0, [{key, value}])
        end
      end

      for key <- [:min_words_vertical, :min_words_horizontal], value <- [-1, 1.5, "3"] do
        assert_raise ArgumentError, ~r/expected #{inspect(key)} to be an integer of zero or more, got:/, fn ->
          PdfExtractor.extract_tables(@test_file_path, 0, [{key, value}])
        end
      end
    end

    test "returns the box of each cell with cells: true" do
      assert PdfExtractor.extract_tables(@test_file_path, 0, cells: true) ==
               {:ok,
                %{
                  0 => [
                    Map.put(@header_table, :cells, [
                      [
                        {29.25, 190.5, 357.75, 211.5},
                        {357.75, 190.5, 432.75, 211.5},
                        {432.75, 190.5, 507.75, 211.5},
                        {507.75, 190.5, 582.75, 211.5}
                      ]
                    ])
                  ]
                }}
    end

    test "the box of a cell is nil where the row has no cell, and floats for integer lines" do
      assert {:ok, %{0 => [_balance, table]}} =
               PdfExtractor.extract_tables(@test_file_path, 0,
                 explicit_vertical_lines: [29.25, 582.75],
                 explicit_horizontal_lines: [235, 252],
                 cells: true
               )

      assert Enum.at(table.cells, 2) == [{29.25, 235.0, 582.75, 252.0}, nil, nil, nil]
      assert length(table.cells) == length(table.rows)
    end

    test "the box of a cell works as an area" do
      assert {:ok, %{0 => [%{cells: [[_item, quantity | _]]}]}} =
               PdfExtractor.extract_tables(@test_file_path, 0, cells: true)

      assert PdfExtractor.extract_text(@test_file_path, %{0 => quantity}) == {:ok, %{0 => "Quantidade"}}
    end

    test "raises when :cells is not a boolean" do
      assert_raise ArgumentError, ~r/expected :cells to be a boolean, got: 1/, fn ->
        PdfExtractor.extract_tables(@test_file_path, 0, cells: 1)
      end
    end

    test "the text options change the text of the cells" do
      lines = [
        vertical_strategy: :explicit,
        horizontal_strategy: :explicit,
        explicit_vertical_lines: @column_lines,
        explicit_horizontal_lines: @row_lines
      ]

      rows = fn opts ->
        assert {:ok, %{0 => [table]}} = PdfExtractor.extract_tables(@test_file_path, 0, lines ++ opts)
        table.rows
      end

      assert rows.([]) == @items_rows
      assert Enum.at(rows.(text_split_at_punctuation: true), 1) == ["Trabalho", "1", "1 500 , 00 €", "1 500 , 00 €"]
      assert Enum.at(rows.(text_split_at_punctuation: ","), 2) == ["Mais trabalho", "1", "25 , 59 €", "25 , 59 €"]
      assert hd(rows.(text_x_tolerance_ratio: 0)) == ["I t e m", "Q u a n t i d a d e", "A v a l i a r", "Q u a n t i a"]
      assert hd(rows.(text_char_dir_render: :rtl)) == ["metI", "edaditnauQ", "railavA", "aitnauQ"]
      assert hd(rows.(text_line_dir_render: :btt)) == hd(@items_rows)

      assert hd(rows.(text_layout: true)) ==
               ["  Item" <> String.duplicate(" ", 39), "  Quantidade", "    Avaliar", "    Quantia"]

      assert [_, "     Quantidade          " | _] = hd(rows.(text_layout: true, text_x_density: 3))
      assert rows.(text_layout: true, text_y_density: 13, text_x_shift: 0, text_y_shift: 0) == rows.(text_layout: true)
      assert rows.(text_layout: false) == @items_rows

      for opts <- [
            [text_keep_blank_chars: true],
            [text_use_text_flow: false],
            [text_expand_ligatures: false],
            [text_line_dir: :ttb, text_char_dir: :ltr],
            [text_line_dir_rotated: :ltr, text_char_dir_rotated: :ttb],
            [text_y_tolerance_ratio: 0.3]
          ] do
        assert {opts, rows.(opts)} == {opts, @items_rows}
      end
    end

    test "the layout of the text is for the cells, not for the words that the text strategy lines up" do
      assert {:ok, %{0 => [table]}} =
               PdfExtractor.extract_tables(@test_file_path, @items_area,
                 vertical_strategy: :text,
                 horizontal_strategy: :text,
                 text_layout: true,
                 text_keep_blank_chars: true
               )

      assert Enum.at(table.rows, 2) ==
               ["Trabalho" <> String.duplicate(" ", 37), "1         ", "1 500,00 €", "1 500,00 €"]
    end

    test "raises for invalid text options" do
      for {opts, message} <- [
            {[text_layout: 1], ~r/expected :text_layout to be a boolean, got: 1/},
            {[text_x_density: 0], ~r/expected :text_x_density to be a positive number/},
            {[text_char_dir: :up], ~r/expected :text_char_dir to be one of \[:ttb, :btt, :ltr, :rtl\]/},
            {[text_split_at_punctuation: 1], ~r/expected :text_split_at_punctuation to be a boolean or a string/},
            {[text_layout_width: 10], ~r/unknown keys \[:text_layout_width\]/},
            {[layout: true], ~r/unknown keys \[:layout\]/}
          ] do
        assert_raise ArgumentError, message, fn ->
          PdfExtractor.extract_tables(@test_file_path, 0, opts)
        end
      end
    end

    test "raises for an unknown strategy" do
      assert_raise ArgumentError, ~r/expected :vertical_strategy to be one of/, fn ->
        PdfExtractor.extract_tables(@test_file_path, [], vertical_strategy: :magic)
      end

      assert_raise ArgumentError, ~r/expected :horizontal_strategy to be one of/, fn ->
        PdfExtractor.extract_tables(@test_file_path, [], horizontal_strategy: "lines")
      end
    end

    test "pages outside the range are just ignored" do
      assert PdfExtractor.extract_tables(@test_file_path, [999]) == {:ok, %{}}
    end

    test "returns error for non-existent file" do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_tables("non_existent_file.pdf")
    end

    test "returns error for invalid pages without crashing the server", %{pid: pid} do
      assert {:error, %FunctionClauseError{}} = PdfExtractor.extract_tables(@test_file_path, "0")
      assert Process.alive?(pid)
      assert PdfExtractor.extract_tables(@test_file_path, 0) == {:ok, %{0 => [@header_table]}}
    end
  end

  describe "extract_tables_from_binary/3" do
    setup do
      [test_file_binary_content: File.read!(@test_file_path)]
    end

    test "takes the same settings as the file version", %{test_file_binary_content: content} do
      opts = [
        vertical_strategy: :explicit,
        horizontal_strategy: :explicit,
        explicit_vertical_lines: [29.25, 357.75, 582.75],
        explicit_horizontal_lines: [190.5, 211.5],
        snap_tolerance: 1,
        cells: true
      ]

      assert {:ok, %{0 => [table]}} = PdfExtractor.extract_tables_from_binary(content, 0, opts)
      assert table.rows == [["Item", "Quantidade Avaliar Quantia"]]
      assert table.cells == [[{29.25, 190.5, 357.75, 211.5}, {357.75, 190.5, 582.75, 211.5}]]
      assert PdfExtractor.extract_tables(@test_file_path, 0, opts) == {:ok, %{0 => [table]}}
    end

    test "extracts the same tables as the file based function", %{
      test_file_binary_content: test_file_binary_content
    } do
      assert PdfExtractor.extract_tables_from_binary(test_file_binary_content) ==
               PdfExtractor.extract_tables(@test_file_path)

      options = [vertical_strategy: :text, horizontal_strategy: :text]

      assert PdfExtractor.extract_tables_from_binary(test_file_binary_content, 0, options) ==
               PdfExtractor.extract_tables(@test_file_path, 0, options)
    end

    test "handles different area specifications for different pages", %{
      test_file_binary_content: test_file_binary_content
    } do
      areas = %{0 => {0, 180, 595, 260}, 1 => [{0, 0, 300, 400}]}

      assert PdfExtractor.extract_tables_from_binary(test_file_binary_content, areas) ==
               {:ok, %{0 => [@header_table], 1 => [[]]}}
    end

    test "returns error for invalid binary without crashing the server", %{pid: pid} do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_tables_from_binary("not a pdf")
      assert Process.alive?(pid)
    end
  end

  describe "extract_chars/3" do
    @char_keys [
      :bottom,
      :fill_color,
      :font_name,
      :font_size,
      :left,
      :mcid,
      :right,
      :stroke_color,
      :tag,
      :text,
      :top,
      :upright
    ]

    test "returns each character with its box, font and colors" do
      assert {:ok, %{0 => chars}} = PdfExtractor.extract_chars(@test_file_path, %{0 => {0, 215, 612, 235}})

      # The spaces that the PDF draws are characters too.
      assert Enum.map_join(chars, & &1.text) == "Trabalho11 500,00 €1 500,00 €"
      assert Enum.all?(chars, &(Enum.sort(Map.keys(&1)) == @char_keys))

      assert hd(chars) == %{
               text: "T",
               left: 44.25,
               top: 221.64225,
               right: 50.158500000000004,
               bottom: 231.39225,
               font_name: "NimbusSans-Bold",
               font_size: 9.75,
               upright: true,
               fill_color: [0.2, 0.2, 0.2],
               stroke_color: [0.2, 0.2, 0.2],
               mcid: nil,
               tag: nil
             }
    end

    test "the characters of a word make up its box" do
      area = %{0 => {0, 215, 612, 235}}

      assert {:ok, %{0 => chars}} = PdfExtractor.extract_chars(@test_file_path, area)
      assert {:ok, %{0 => [word | _]}} = PdfExtractor.extract_words(@test_file_path, area)

      letters = Enum.take(chars, 8)

      assert Enum.map_join(letters, & &1.text) == word.text
      assert {hd(letters).left, List.last(letters).right} == {word.left, word.right}
      assert Enum.all?(letters, &(&1.top == word.top and &1.bottom == word.bottom))
    end

    test "returns every page by default, and the pages asked for" do
      assert {:ok, pages} = PdfExtractor.extract_chars(@test_file_path)
      assert Map.new(pages, fn {page, chars} -> {page, length(chars)} end) == %{0 => 249, 1 => 514}

      assert {:ok, %{1 => chars}} = PdfExtractor.extract_chars(@test_file_path, 1)
      assert chars == pages[1]
    end

    test "gives one list for each area, with the characters fully inside it" do
      assert {:ok, %{0 => [none, title]}} =
               PdfExtractor.extract_chars(@test_file_path, %{0 => [{0, 0, 10, 10}, {0, 20, 612, 60}]})

      assert none == []
      assert Enum.map_join(title, & &1.text) == "FATURAText Example Bill"
    end

    test "tells the marked content, the ligatures, the rotated and the patterned characters apart" do
      content = """
      /P <</MCID 3>> BDC BT /F1 12 Tf 72 700 Td (Hi) Tj ET EMC
      BT /F1 12 Tf 72 600 Td (\\256) Tj ET
      /Span <</ActualText (Yo)>> BDC BT /F1 12 Tf 72 500 Td (abc) Tj ET EMC
      BT /F1 12 Tf 0 1 -1 0 300 400 Tm (U) Tj ET
      /Pattern cs /P1 scn BT /F1 12 Tf 72 300 Td (H) Tj ET
      """

      assert {:ok, %{0 => [h, i, ligature, actual, rotated, patterned]}} =
               PdfExtractor.extract_chars_from_binary(build_pdf(content, font: true), 0)

      assert {h.text, h.mcid, h.tag} == {"H", 3, "P"}
      assert {i.text, i.mcid, i.tag} == {"i", 3, "P"}
      # A character keeps its ligature: expanding it is for words and text.
      assert {ligature.text, ligature.mcid, ligature.tag} == {"ﬁ", nil, nil}
      assert {actual.text, actual.mcid, actual.tag} == {"Yo", nil, "Span"}
      assert {rotated.text, rotated.upright} == {"U", false}
      assert Enum.all?([h, i, ligature, actual, patterned], & &1.upright)
      assert {patterned.text, patterned.fill_color, patterned.stroke_color} == {"H", nil, [0.0]}
      assert h.font_name == "Helvetica" and h.font_size == 12.0
    end

    test "reads an encrypted file with its password" do
      opts = [password: @encrypted_file_unlock]

      assert {:ok, %{0 => chars}} = PdfExtractor.extract_chars(@encrypted_file_path, 0, opts)
      assert {:ok, %{0 => ^chars}} = PdfExtractor.extract_chars(@test_file_path, 0)
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_chars(@encrypted_file_path, 0)
    end

    test "returns an error for a file that does not exist", %{pid: pid} do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_chars("priv/fixtures/missing.pdf")
      assert Process.alive?(pid)
    end

    test "the binary version returns the same characters" do
      content = File.read!(@test_file_path)
      area = %{1 => [{0, 0, 300, 300}, {0, 300, 596, 842}]}

      assert {:ok, chars} = PdfExtractor.extract_chars_from_binary(content, area)
      assert PdfExtractor.extract_chars(@test_file_path, area) == {:ok, chars}
    end

    test "raises for invalid options" do
      for function <- [:extract_chars, :extract_images, :extract_shapes] do
        assert_raise ArgumentError, ~r/unknown keys \[:font\]/, fn ->
          apply(PdfExtractor, function, [@test_file_path, 0, [font: true]])
        end

        assert_raise ArgumentError, ~r/password/, fn ->
          apply(PdfExtractor, function, [@test_file_path, 0, [password: 1]])
        end
      end
    end
  end

  describe "extract_images/3" do
    @book_file_path "priv/fixtures/frankenstein-mary-shelley.pdf"
    @cover %{
      name: "Image0",
      left: 0.0,
      top: 0.0,
      right: 612.0,
      bottom: 792.0,
      pixel_width: 1600,
      pixel_height: 2400,
      bits: 8,
      color_space: "DeviceRGB",
      mask: false,
      mcid: nil,
      tag: nil
    }
    @logo %{
      name: "X5",
      left: 76.31999682,
      top: 138.71999422,
      right: 117.11999512,
      bottom: 171.11999287000003,
      pixel_width: 170,
      pixel_height: 135,
      bits: 8,
      color_space: "DeviceRGB",
      mask: false,
      mcid: nil,
      tag: nil
    }

    test "lists the images of each page with their box and the size of their picture" do
      assert PdfExtractor.extract_images(@book_file_path, [0, 1, 2]) ==
               {:ok, %{0 => [@cover], 1 => [@logo], 2 => []}}
    end

    test "a page without images gives an empty list" do
      assert PdfExtractor.extract_images(@test_file_path) == {:ok, %{0 => [], 1 => []}}
    end

    test "gives one list for each area, with the images fully inside it" do
      areas = %{1 => [{0, 0, 612, 200}, {0, 200, 612, 792}, {80, 140, 110, 170}]}

      assert PdfExtractor.extract_images(@book_file_path, areas) == {:ok, %{1 => [[@logo], [], []]}}
    end

    test "reads the images written inside the page content" do
      content =
        "q 100 0 0 50 72 600 cm BI /W 2 /H 2 /CS /G /BPC 8 ID abcd EI Q " <>
          "q 20 0 0 20 300 300 cm BI /W 8 /H 1 /IM true /BPC 1 ID U EI Q " <>
          "q 10 0 0 10 400 400 cm BI /W 1 /H 1 /CS /CMYK /BPC 8 ID abcd EI Q "

      assert {:ok, %{0 => [gray, stencil, cmyk]}} = PdfExtractor.extract_images_from_binary(build_pdf(content, []), 0)

      assert gray == %{
               name: nil,
               left: 72.0,
               top: 142.0,
               right: 172.0,
               bottom: 192.0,
               pixel_width: 2,
               pixel_height: 2,
               bits: 8,
               color_space: "DeviceGray",
               mask: false,
               mcid: nil,
               tag: nil
             }

      assert stencil == %{
               name: nil,
               left: 300.0,
               top: 472.0,
               right: 320.0,
               bottom: 492.0,
               pixel_width: 8,
               pixel_height: 1,
               bits: 1,
               color_space: nil,
               mask: true,
               mcid: nil,
               tag: nil
             }

      assert {cmyk.color_space, cmyk.pixel_width, cmyk.pixel_height} == {"DeviceCMYK", 1, 1}
    end

    test "the box of an image renders as its picture" do
      box = {@logo.left, @logo.top, @logo.right, @logo.bottom}

      assert {:ok, %{1 => png}} = PdfExtractor.render_pages(@book_file_path, %{1 => box}, width: @logo.pixel_width)
      assert png_size(png) == {@logo.pixel_width, @logo.pixel_height}
    end

    test "the binary version returns the same images" do
      content = File.read!(@book_file_path)

      assert PdfExtractor.extract_images_from_binary(content, [0, 1]) == {:ok, %{0 => [@cover], 1 => [@logo]}}
    end

    test "returns an error for bytes that are not a PDF", %{pid: pid} do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_images_from_binary("not a PDF", 0)
      assert Process.alive?(pid)
    end
  end

  describe "extract_shapes/3" do
    # A red line, a blue rectangle with a gray outline, a filled curve, an outlined triangle, a
    # path that is never painted, and a dashed line.
    @shapes_content """
    2 w 1 0 0 RG 72 700 m 300 700 l S
    0 0 1 rg 0.5 G 100 500 200 100 re B
    0 1 0 0 k 72 300 m 100 350 150 350 200 300 c f
    50 50 m 60 60 l 70 50 l h S
    10 10 5 5 re n
    [3 1] 0 d 400 100 m 400 200 l S
    """

    test "returns the lines, then the rectangles, then the curves" do
      assert {:ok, %{0 => [red, dashed, rect, bend, triangle]}} =
               PdfExtractor.extract_shapes_from_binary(build_pdf(@shapes_content, []), 0)

      assert red == %{
               type: :line,
               left: 72.0,
               top: 92.0,
               right: 300.0,
               bottom: 92.0,
               line_width: 2.0,
               stroke: true,
               fill: false,
               stroke_color: [1.0, 0.0, 0.0],
               fill_color: [0.0],
               points: [{72.0, 92.0}, {300.0, 92.0}],
               mcid: nil,
               tag: nil
             }

      assert {dashed.type, dashed.left, dashed.right, dashed.top, dashed.bottom} ==
               {:line, 400.0, 400.0, 592.0, 692.0}

      assert rect == %{
               type: :rect,
               left: 100.0,
               top: 192.0,
               right: 300.0,
               bottom: 292.0,
               line_width: 2.0,
               stroke: true,
               fill: true,
               stroke_color: [0.5],
               fill_color: [0.0, 0.0, 1.0],
               points: [{100.0, 292.0}, {300.0, 292.0}, {300.0, 192.0}, {100.0, 192.0}],
               mcid: nil,
               tag: nil
             }

      # A curve lists where each of its parts ends, not the points that bend it.
      assert {bend.type, bend.stroke, bend.fill, bend.fill_color} == {:curve, false, true, [0.0, 1.0, 0.0, 0.0]}
      assert bend.points == [{72.0, 492.0}, {200.0, 492.0}]

      assert {triangle.type, triangle.stroke, triangle.fill} == {:curve, true, false}
      assert triangle.points == [{50.0, 742.0}, {60.0, 732.0}, {70.0, 742.0}, {50.0, 742.0}]
      assert {triangle.left, triangle.top, triangle.right, triangle.bottom} == {50.0, 732.0, 70.0, 742.0}
    end

    test "counts the shapes of an invoice" do
      assert {:ok, pages} = PdfExtractor.extract_shapes(@test_file_path)

      assert Map.new(pages, fn {page, shapes} -> {page, Enum.frequencies_by(shapes, & &1.type)} end) ==
               %{0 => %{rect: 2, curve: 3}, 1 => %{line: 2, rect: 735, curve: 2}}

      assert [across, down] = Enum.filter(pages[1], &(&1.type == :line))
      assert {across.left, across.right, across.top, across.bottom} == {0.0, 595.2756, 544.25195, 544.25195}
      assert {down.left, down.right, down.top, down.bottom} == {175.74803, 175.74803, 544.25195, 841.88975}
      assert across.line_width == 0.5
    end

    test "the shapes behind a table give its borders" do
      area = %{0 => {0, 180, 612, 215}}

      assert {:ok, %{0 => shapes}} = PdfExtractor.extract_shapes(@test_file_path, area)
      assert shapes |> Enum.flat_map(&[&1.left, &1.right]) |> Enum.uniq() |> Enum.sort() == @column_lines
      assert shapes |> Enum.flat_map(&[&1.top, &1.bottom]) |> Enum.uniq() |> Enum.sort() == [190.5, 211.5]
    end

    test "gives one list for each area, with the shapes fully inside it" do
      pdf = build_pdf(@shapes_content, [])

      assert {:ok, %{0 => [[dashed, triangle], []]}} =
               PdfExtractor.extract_shapes_from_binary(pdf, %{0 => [{0, 500, 612, 792}, {0, 0, 10, 10}]})

      assert {dashed.type, triangle.type} == {:line, :curve}
    end

    test "a shape that crosses the page edge keeps its real box" do
      assert {:ok, %{0 => [line, rect]}} = PdfExtractor.extract_shapes("priv/fixtures/off-page-edge.pdf", 0)

      assert {line.type, line.left, line.right} == {:line, 100.0, 100.0}
      assert {rect.type, rect.left, rect.right} == {:rect, -10.0, 190.0}
    end

    test "the binary version returns the same shapes" do
      content = File.read!(@test_file_path)

      assert {:ok, shapes} = PdfExtractor.extract_shapes_from_binary(content, 0)
      assert PdfExtractor.extract_shapes(@test_file_path, 0) == {:ok, shapes}
    end

    test "reads an encrypted file with its password" do
      opts = [password: @encrypted_file_unlock]

      assert {:ok, %{0 => shapes}} = PdfExtractor.extract_shapes(@encrypted_file_path, 0, opts)
      assert length(shapes) == 5
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_shapes(@encrypted_file_path, 0)
    end
  end

  describe "extract_text_boxes/3" do
    # Two columns of two lines each, and one more line further down.
    @columns_content "BT /F1 12 Tf 72 700 Td (Left one) Tj 0 -14 Td (Left two) Tj ET " <>
                       "BT /F1 12 Tf 130 700 Td (Right one) Tj 0 -14 Td (Right two) Tj ET " <>
                       "BT /F1 12 Tf 72 600 Td (Next) Tj ET\n"

    defp columns_pdf, do: build_pdf(@columns_content, font: true)

    defp box_texts(pdf, pages, opts) do
      assert {:ok, %{0 => boxes}} = PdfExtractor.extract_text_boxes_from_binary(pdf, pages, opts)
      Enum.map(boxes, & &1.text)
    end

    test "returns the blocks of text in reading order, one column after the other" do
      pdf = columns_pdf()

      assert PdfExtractor.extract_text_from_binary(pdf, 0) ==
               {:ok, %{0 => "Left one Right one\nLeft two Right two\nNext"}}

      assert PdfExtractor.extract_text_boxes_from_binary(pdf, 0) ==
               {:ok,
                %{
                  0 => [
                    %{
                      text: "Left one\nLeft two",
                      left: 72.0,
                      top: 82.48400000000004,
                      right: 115.368,
                      bottom: 108.48400000000004,
                      vertical: false
                    },
                    %{
                      text: "Right one\nRight two",
                      left: 130.0,
                      top: 82.48400000000004,
                      right: 181.35999999999999,
                      bottom: 108.48400000000004,
                      vertical: false
                    },
                    %{
                      text: "Next",
                      left: 72.0,
                      top: 182.48400000000004,
                      right: 96.672,
                      bottom: 194.48400000000004,
                      vertical: false
                    }
                  ]
                }}
    end

    test "reads the paragraphs of a book and the labels of an invoice" do
      assert {:ok, %{5 => paragraphs}} = PdfExtractor.extract_text_boxes(@book_file_path, 5)
      assert length(paragraphs) == 5
      assert String.starts_with?(hd(paragraphs).text, "Everything must have a beginning")
      assert Enum.any?(paragraphs, &(&1.text =~ "\n"))
      refute Enum.any?(paragraphs, &String.ends_with?(&1.text, "\n"))

      assert {:ok, %{0 => labels}} = PdfExtractor.extract_text_boxes(@test_file_path, 0)
      assert length(labels) == 27
      assert Enum.take(Enum.map(labels, & &1.text), 3) == ["Text Example Bill", "Projeto de lei para:", "Elixir Company"]
    end

    test "line_margin sets how far apart the lines of a box can be" do
      area = %{0 => {0, 110, 300, 160}}

      assert {:ok, %{0 => [first, second]}} = PdfExtractor.extract_text_boxes(@test_file_path, area)
      assert {first.text, second.text} == {"Projeto de lei para:", "Elixir Company"}

      assert PdfExtractor.extract_text_boxes(@test_file_path, area, line_margin: 1) ==
               {:ok,
                %{
                  0 => [
                    %{
                      text: "Projeto de lei para:\nElixir Company",
                      left: 48.0,
                      top: 124.14224999999999,
                      right: 130.191,
                      bottom: 149.64225,
                      vertical: false
                    }
                  ]
                }}

      assert box_texts(columns_pdf(), 0, line_margin: 8) == ["Right one\nRight two", "Left one\nLeft two\nNext"]
    end

    test "boxes_flow: false orders the boxes by where they start" do
      texts = fn opts ->
        assert {:ok, %{0 => boxes}} = PdfExtractor.extract_text_boxes(@test_file_path, 0, opts)
        Enum.map(boxes, & &1.text)
      end

      assert Enum.take(texts.(line_margin: 2), 2) != Enum.take(texts.(line_margin: 2, boxes_flow: false), 2)

      assert Enum.take(texts.(line_margin: 2, boxes_flow: false), 3) ==
               ["Text Example Bill", "Data:\nSaldo devedor:", "FATURA\n# 2025010002\nJun 21, 2025\n1 525,59 €"]
    end

    test "detect_vertical finds the text that runs down the page" do
      content =
        "BT /F1 12 Tf 300 700 Td (A) Tj 0 -14 Td (B) Tj 0 -14 Td (C) Tj 0 -14 Td (D) Tj ET " <>
          "BT /F1 12 Tf 72 700 Td (Across the page) Tj ET\n"

      pdf = build_pdf(content, font: true)

      assert {:ok, %{0 => [across, lines]}} = PdfExtractor.extract_text_boxes_from_binary(pdf, 0)
      assert {across.text, across.vertical} == {"Across the page", false}
      assert {lines.text, lines.vertical} == {"A\nB\nC\nD", false}

      assert {:ok, %{0 => [^across, down]}} =
               PdfExtractor.extract_text_boxes_from_binary(pdf, 0, detect_vertical: true)

      assert {down.text, down.vertical} == {"A B C D", true}
      assert {down.left, down.top, down.right, down.bottom} == {lines.left, lines.top, lines.right, lines.bottom}
    end

    test "takes the other layout analysis options" do
      pdf = columns_pdf()
      boxes = box_texts(pdf, 0, [])

      for opts <- [
            [char_margin: 0.5],
            [word_margin: 5],
            [line_overlap: 0.9],
            [boxes_flow: -1],
            [boxes_flow: 1.0],
            [all_texts: true],
            [detect_vertical: false, line_margin: nil, boxes_flow: nil]
          ] do
        assert {opts, box_texts(pdf, 0, opts)} == {opts, boxes}
      end
    end

    test "gives one list for each area, with the boxes fully inside it" do
      areas = %{0 => [{0, 0, 612, 110}, {0, 150, 612, 792}, {0, 0, 100, 100}]}

      assert {:ok, %{0 => [top, bottom, none]}} =
               PdfExtractor.extract_text_boxes_from_binary(columns_pdf(), areas)

      assert Enum.map(top, & &1.text) == ["Left one\nLeft two", "Right one\nRight two"]
      assert Enum.map(bottom, & &1.text) == ["Next"]
      assert none == []
    end

    test "takes an area mode" do
      pdf = columns_pdf()
      area = %{0 => {0, 0, 100, 110}}

      assert box_texts(pdf, area, []) == []
      assert box_texts(pdf, area, area_mode: :outside) == ["Right one\nRight two", "Next"]

      assert {:ok, %{0 => [cut]}} = PdfExtractor.extract_text_boxes_from_binary(pdf, area, area_mode: :crop)
      assert {cut.text, cut.left, cut.right} == {"Left one\nLeft two", 72.0, 100.0}
    end

    test "the file version returns the same boxes, also with a password" do
      content = File.read!(@test_file_path)
      opts = [password: @encrypted_file_unlock]

      assert {:ok, boxes} = PdfExtractor.extract_text_boxes_from_binary(content, 0)
      assert PdfExtractor.extract_text_boxes(@test_file_path, 0) == {:ok, boxes}
      assert PdfExtractor.extract_text_boxes(@encrypted_file_path, 0, opts) == {:ok, boxes}
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_text_boxes(@encrypted_file_path, 0)
    end

    test "raises for invalid options" do
      for {opts, message} <- [
            {[line_margin: -1], ~r/expected :line_margin to be a number of zero or more, got: -1/},
            {[char_margin: "2"], ~r/expected :char_margin to be a number of zero or more/},
            {[word_margin: :small], ~r/expected :word_margin to be a number of zero or more/},
            {[line_overlap: -0.5], ~r/expected :line_overlap to be a number of zero or more/},
            {[boxes_flow: 2], ~r/expected :boxes_flow to be a number from -1 to 1, or false, got: 2/},
            {[boxes_flow: true], ~r/expected :boxes_flow to be a number from -1 to 1, or false, got: true/},
            {[detect_vertical: 1], ~r/expected :detect_vertical to be a boolean/},
            {[all_texts: "yes"], ~r/expected :all_texts to be a boolean/},
            {[layout: true], ~r/unknown keys \[:layout\]/},
            {[dedupe_chars: true], ~r/unknown keys \[:dedupe_chars\]/}
          ] do
        assert_raise ArgumentError, message, fn ->
          PdfExtractor.extract_text_boxes(@test_file_path, 0, opts)
        end
      end

      assert_raise ArgumentError, ~r/unknown keys \[:line_margin\]/, fn ->
        PdfExtractor.extract_text(@test_file_path, 0, line_margin: 1)
      end
    end
  end

  describe "reading options" do
    # A word drawn twice, a third of a point apart, to look bold. Then a word with a ligature.
    @bold_content "BT /F1 12 Tf 72 700 Td (Bold) Tj ET BT /F1 12 Tf 72.3 700 Td (Bold) Tj ET " <>
                    "BT /F1 12 Tf 150 700 Td (\\256n) Tj ET\n"

    defp bold_pdf, do: build_pdf(@bold_content, font: true)

    test "dedupe_chars drops the characters drawn again on top of themselves" do
      pdf = bold_pdf()

      assert PdfExtractor.extract_text_from_binary(pdf, 0) == {:ok, %{0 => "BBoolldd fin"}}
      assert PdfExtractor.extract_text_from_binary(pdf, 0, dedupe_chars: true) == {:ok, %{0 => "Bold fin"}}
      assert PdfExtractor.extract_text_from_binary(pdf, 0, dedupe_chars: false) == {:ok, %{0 => "BBoolldd fin"}}
    end

    test "dedupe_tolerance sets how far apart the two characters can be" do
      pdf = bold_pdf()
      text = fn opts -> PdfExtractor.extract_text_from_binary(pdf, 0, opts) end

      assert text.(dedupe_chars: true, dedupe_tolerance: 0.1) == {:ok, %{0 => "BBoolldd fin"}}
      assert text.(dedupe_chars: true, dedupe_tolerance: 0.5) == {:ok, %{0 => "Bold fin"}}
      assert text.(dedupe_chars: true, dedupe_tolerance: nil) == {:ok, %{0 => "Bold fin"}}
      # The tolerance alone does not turn it on.
      assert text.(dedupe_tolerance: 5) == {:ok, %{0 => "BBoolldd fin"}}
    end

    test "dedupe_chars works for words, characters, searches, lines and tables" do
      pdf = bold_pdf()
      opts = [dedupe_chars: true]

      assert {:ok, %{0 => words}} = PdfExtractor.extract_words_from_binary(pdf, 0, opts)
      assert Enum.map(words, & &1.text) == ["Bold", "fin"]

      assert {:ok, %{0 => chars}} = PdfExtractor.extract_chars_from_binary(pdf, 0, opts)
      assert Enum.map_join(chars, & &1.text) == "Boldﬁn"

      assert PdfExtractor.search_from_binary(pdf, "Bold", 0) == {:ok, %{0 => []}}
      assert {:ok, %{0 => [%{text: "Bold"}]}} = PdfExtractor.search_from_binary(pdf, "Bold", 0, opts)

      assert {:ok, %{0 => [%{text: "Bold fin"}]}} = PdfExtractor.extract_text_lines_from_binary(pdf, 0, opts)

      lines = [
        vertical_strategy: :explicit,
        horizontal_strategy: :explicit,
        explicit_vertical_lines: [60, 140, 200],
        explicit_horizontal_lines: [80, 100]
      ]

      assert {:ok, %{0 => [%{rows: [["BBoolldd", "fin"]]}]}} = PdfExtractor.extract_tables_from_binary(pdf, 0, lines)

      assert {:ok, %{0 => [%{rows: [["Bold", "fin"]]}]}} =
               PdfExtractor.extract_tables_from_binary(pdf, 0, lines ++ opts)
    end

    test "dedupe_chars works together with areas" do
      assert PdfExtractor.extract_text_from_binary(bold_pdf(), %{0 => [{0, 80, 140, 100}, {140, 80, 300, 100}]},
               dedupe_chars: true
             ) == {:ok, %{0 => ["Bold", "fin"]}}
    end

    test "unicode_norm rewrites the characters in a Unicode normal form" do
      pdf = bold_pdf()

      text = fn opts ->
        PdfExtractor.extract_text_from_binary(pdf, 0, [dedupe_chars: true, expand_ligatures: false] ++ opts)
      end

      assert text.([]) == {:ok, %{0 => "Bold ﬁn"}}
      assert text.(unicode_norm: nil) == {:ok, %{0 => "Bold ﬁn"}}
      assert text.(unicode_norm: :nfc) == {:ok, %{0 => "Bold ﬁn"}}
      assert text.(unicode_norm: :nfd) == {:ok, %{0 => "Bold ﬁn"}}
      assert text.(unicode_norm: :nfkc) == {:ok, %{0 => "Bold fin"}}
      assert text.(unicode_norm: :nfkd) == {:ok, %{0 => "Bold fin"}}
    end

    test "unicode_norm works for characters, words and text boxes" do
      pdf = bold_pdf()
      opts = [unicode_norm: :nfkc]

      assert {:ok, %{0 => chars}} = PdfExtractor.extract_chars_from_binary(pdf, 0, opts ++ [dedupe_chars: true])
      assert Enum.map(chars, & &1.text) == ["B", "o", "l", "d", "fi", "n"]

      assert {:ok, %{0 => [_bold, word]}} =
               PdfExtractor.extract_words_from_binary(pdf, 0, opts ++ [expand_ligatures: false])

      assert word.text == "fin"

      assert {:ok, %{0 => [_, %{text: "ﬁn"}]}} = PdfExtractor.extract_text_boxes_from_binary(pdf, 0)
      assert {:ok, %{0 => [_, %{text: "fin"}]}} = PdfExtractor.extract_text_boxes_from_binary(pdf, 0, opts)
    end

    test "unicode_norm splits a letter from its accent" do
      assert {:ok, %{0 => composed}} = PdfExtractor.extract_text(@test_file_path, %{0 => {0, 180, 612, 215}})
      assert composed == "Item Quantidade Avaliar Quantia"

      assert {:ok, %{0 => text}} = PdfExtractor.extract_text("priv/fixtures/annotations.pdf", 0)
      assert {:ok, %{0 => ^text}} = PdfExtractor.extract_text("priv/fixtures/annotations.pdf", 0, unicode_norm: :nfd)

      assert {:ok, %{1 => nfc}} = PdfExtractor.extract_text(@test_file_path, 1, unicode_norm: :nfc)
      assert {:ok, %{1 => nfd}} = PdfExtractor.extract_text(@test_file_path, 1, unicode_norm: :nfd)
      assert String.normalize(nfc, :nfd) == nfd
      assert String.normalize(nfd, :nfc) == nfc
    end

    test "raises for invalid values" do
      for {opts, message} <- [
            {[unicode_norm: :nfx], ~r/expected :unicode_norm to be one of \[:nfc, :nfd, :nfkc, :nfkd\], got: :nfx/},
            {[unicode_norm: "NFC"], ~r/expected :unicode_norm to be one of/},
            {[dedupe_chars: 1], ~r/expected :dedupe_chars to be a boolean, got: 1/},
            {[dedupe_chars: nil], ~r/expected :dedupe_chars to be a boolean, got: nil/},
            {[dedupe_tolerance: -1], ~r/expected :dedupe_tolerance to be a number of zero or more, got: -1/}
          ],
          function <- [:extract_text, :extract_words, :extract_text_lines, :extract_chars, :extract_tables] do
        assert_raise ArgumentError, message, fn ->
          apply(PdfExtractor, function, [@test_file_path, 0, opts])
        end
      end

      for function <- [:extract_images, :extract_shapes, :extract_hyperlinks, :extract_page_info, :render_pages] do
        assert_raise ArgumentError, ~r/unknown keys \[:dedupe_chars\]/, fn ->
          apply(PdfExtractor, function, [@test_file_path, 0, [dedupe_chars: true]])
        end

        assert_raise ArgumentError, ~r/unknown keys \[:unicode_norm\]/, fn ->
          apply(PdfExtractor, function, [@test_file_path, 0, [unicode_norm: :nfc]])
        end
      end
    end
  end

  describe "area modes" do
    # The left edge of the area runs through the word "Trabalho".
    @cut_area %{0 => {0, 215, 60, 235}}
    # The right edge of the area runs through the second header cell of the item table.
    @cut_table %{0 => {0, 180, 400, 260}}

    test "within keeps what fits fully inside the area, and is the default" do
      assert PdfExtractor.extract_text(@test_file_path, @cut_area) == {:ok, %{0 => "Tra"}}
      assert PdfExtractor.extract_text(@test_file_path, @cut_area, area_mode: :within) == {:ok, %{0 => "Tra"}}
    end

    test "crop also keeps what the edge cuts through, and cuts its box" do
      assert PdfExtractor.extract_text(@test_file_path, @cut_area, area_mode: :crop) == {:ok, %{0 => "Trab"}}

      assert PdfExtractor.extract_words(@test_file_path, @cut_area, area_mode: :crop) ==
               {:ok, %{0 => [%{text: "Trab", left: 44.25, right: 60.0, top: 221.64225, bottom: 231.39225}]}}

      assert {:ok, %{0 => chars}} = PdfExtractor.extract_chars(@test_file_path, @cut_area, area_mode: :crop)
      assert Enum.map(chars, & &1.text) == ["T", "r", "a", "b"]
      assert List.last(chars).right == 60.0
    end

    test "outside keeps what lies fully outside the area" do
      assert {:ok, %{0 => all}} = PdfExtractor.extract_words(@test_file_path, 0)
      assert {:ok, %{0 => outside}} = PdfExtractor.extract_words(@test_file_path, @cut_area, area_mode: :outside)

      # The edge cuts the "b", which is then neither inside nor outside.
      assert Enum.map(outside, & &1.text) ==
               Enum.map(all, &if(&1.text == "Trabalho", do: "alho", else: &1.text))

      assert {:ok, %{0 => text}} = PdfExtractor.extract_text(@test_file_path, @cut_area, area_mode: :outside)
      assert String.starts_with?(text, "Text Example Bill FATURA\n")
      refute text =~ "Trabalho"
      assert text =~ "Mais trabalho"
    end

    test "every content is either outside an area or touched by it" do
      for function <- [:extract_chars, :extract_shapes] do
        assert {:ok, %{0 => all}} = apply(PdfExtractor, function, [@test_file_path, 0])

        assert {:ok, %{0 => crop}} = apply(PdfExtractor, function, [@test_file_path, @cut_table, [area_mode: :crop]])

        assert {:ok, %{0 => outside}} =
                 apply(PdfExtractor, function, [@test_file_path, @cut_table, [area_mode: :outside]])

        assert {:ok, %{0 => within}} = apply(PdfExtractor, function, [@test_file_path, @cut_table])

        assert {function, length(crop) + length(outside)} == {function, length(all)}
        assert length(within) < length(crop)
        assert Enum.all?(outside, &(&1 in all))
      end
    end

    test "sets what the lines of a table are built from" do
      assert PdfExtractor.extract_tables(@test_file_path, @cut_table) == {:ok, %{0 => []}}

      assert PdfExtractor.extract_tables(@test_file_path, @cut_table, area_mode: :crop) ==
               {:ok, %{0 => [%{rows: [["Item", "Quanti"]], left: 29.25, top: 190.5, right: 400.0, bottom: 211.5}]}}

      assert {:ok, %{0 => [_table]}} =
               PdfExtractor.extract_tables(@test_file_path, %{0 => {0, 0, 10, 10}}, area_mode: :outside)
    end

    test "works for shapes" do
      edges = fn opts ->
        assert {:ok, %{0 => shapes}} = PdfExtractor.extract_shapes(@test_file_path, @cut_table, opts)
        Enum.map(shapes, &{&1.type, &1.left, &1.right})
      end

      assert edges.([]) == [{:curve, 29.25, 357.75}]
      assert edges.(area_mode: :crop) == [{:rect, 357.75, 400.0}, {:curve, 29.25, 357.75}]

      assert edges.(area_mode: :outside) ==
               [{:rect, 432.75, 507.75}, {:curve, 507.75, 582.75}, {:curve, 317.25, 586.5}]
    end

    test "works for images" do
      area = %{1 => {80, 140, 110, 170}}

      assert PdfExtractor.extract_images(@book_file_path, area) == {:ok, %{1 => []}}
      assert PdfExtractor.extract_images(@book_file_path, area, area_mode: :outside) == {:ok, %{1 => []}}

      assert PdfExtractor.extract_images(@book_file_path, area, area_mode: :crop) ==
               {:ok, %{1 => [%{@logo | left: 80.0, top: 140.0, right: 110.0, bottom: 170.0}]}}

      assert PdfExtractor.extract_images(@book_file_path, %{1 => {0, 0, 10, 10}}, area_mode: :outside) ==
               {:ok, %{1 => [@logo]}}
    end

    test "works for links and annotations" do
      file = "priv/fixtures/annotations.pdf"
      area = %{0 => {0, 70, 100, 130}}

      links = fn opts ->
        assert {:ok, %{0 => links}} = PdfExtractor.extract_hyperlinks(file, area, opts)
        Enum.map(links, &{&1.uri, &1.left, &1.right})
      end

      assert links.([]) == []

      assert links.(area_mode: :crop) ==
               [{"https://hexdocs.pm/pdf_extractor", 70.0, 100.0}, {"mailto:hello@example.com", 70.0, 100.0}]

      assert links.(area_mode: :outside) == []

      assert {:ok, %{0 => all}} = PdfExtractor.extract_annotations(file, 0)
      assert {:ok, %{0 => crop}} = PdfExtractor.extract_annotations(file, area, area_mode: :crop)
      assert {:ok, %{0 => outside}} = PdfExtractor.extract_annotations(file, area, area_mode: :outside)
      assert length(crop) + length(outside) == length(all)
      assert Enum.all?(outside, &(&1 in all))
    end

    test "applies to each area of a list" do
      areas = %{0 => [{0, 215, 60, 235}, {0, 235, 60, 255}]}

      assert PdfExtractor.extract_text(@test_file_path, areas, area_mode: :crop) == {:ok, %{0 => ["Trab", "Mai"]}}
      assert PdfExtractor.extract_text(@test_file_path, areas) == {:ok, %{0 => ["Tra", "Ma"]}}

      assert {:ok, %{0 => [first, second]}} = PdfExtractor.extract_text(@test_file_path, areas, area_mode: :outside)
      assert first =~ "Mais trabalho" and not (first =~ "Trabalho")
      assert second =~ "Trabalho" and not (second =~ "Mais trabalho")
    end

    test "the binary versions take the mode" do
      content = File.read!(@test_file_path)

      assert PdfExtractor.extract_text_from_binary(content, @cut_area, area_mode: :crop) == {:ok, %{0 => "Trab"}}

      assert {:ok, %{0 => [%{text: "Trab"}]}} =
               PdfExtractor.extract_text_lines_from_binary(content, @cut_area, area_mode: :crop)

      assert {:ok, %{0 => [%{text: "Tra"}]}} = PdfExtractor.search_from_binary(content, "Tra", @cut_area)

      assert {:ok, %{0 => [%{text: "Trab"}]}} =
               PdfExtractor.search_from_binary(content, "Trab", @cut_area, area_mode: :crop)
    end

    test "an area outside the page is an error in every mode", %{pid: pid} do
      for mode <- [:within, :crop, :outside] do
        assert {:error, %Pythonx.Error{}} =
                 PdfExtractor.extract_text(@test_file_path, %{0 => {700, 900, 800, 950}}, area_mode: mode)
      end

      assert Process.alive?(pid)
    end

    test "raises for an unknown mode, and for functions that do not take one" do
      for function <- [:extract_text, :extract_words, :extract_chars, :extract_images, :extract_shapes],
          mode <- [:inside, "crop", nil] do
        assert_raise ArgumentError, ~r/expected :area_mode to be one of \[:within, :crop, :outside\]/, fn ->
          apply(PdfExtractor, function, [@test_file_path, 0, [area_mode: mode]])
        end
      end

      for function <- [:render_pages, :extract_page_info] do
        assert_raise ArgumentError, ~r/unknown keys \[:area_mode\]/, fn ->
          apply(PdfExtractor, function, [@test_file_path, 0, [area_mode: :crop]])
        end
      end
    end
  end

  describe "repair options" do
    @missing_gs "/nonexistent/gs"
    @item_line %{0 => {0, 215, 612, 235}}
    @item_text "Trabalho 1 1 500,00 € 1 500,00 €"

    test "returns an error when Ghostscript is not found", %{pid: pid} do
      opts = [repair: true, gs_path: @missing_gs]

      assert {:error, %Pythonx.Error{} = error} = PdfExtractor.extract_text(@test_file_path, 0, opts)
      assert Exception.message(error) =~ "No such file or directory"

      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_text_from_binary(File.read!(@test_file_path), 0, opts)
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_metadata(@test_file_path, opts)
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_page_info(@test_file_path, 0, opts)
      assert {:error, %Pythonx.Error{}} = PdfExtractor.render_pages(@test_file_path, 0, opts)
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_tables(@test_file_path, 0, opts)
      assert Process.alive?(pid)
    end

    test "the other repair options do nothing without repair: true" do
      opts = [gs_path: @missing_gs, repair_setting: :screen]

      assert PdfExtractor.extract_text(@test_file_path, @item_line, opts) == {:ok, %{0 => @item_text}}

      assert PdfExtractor.extract_text(@test_file_path, @item_line, opts ++ [repair: false]) ==
               {:ok, %{0 => @item_text}}
    end

    test "raises for invalid values" do
      for {opts, message} <- [
            {[repair: 1], ~r/expected :repair to be a boolean, got: 1/},
            {[repair: nil], ~r/expected :repair to be a boolean, got: nil/},
            {[repair_setting: :best],
             ~r/expected :repair_setting to be one of \[:default, :prepress, :printer, :ebook, :screen\]/},
            {[repair_setting: "screen"], ~r/expected :repair_setting to be one of/},
            {[gs_path: :gs], ~r/expected :gs_path to be a string, got: :gs/},
            {[gs_path: <<255>>], ~r/expected :gs_path to be a string/}
          ],
          function <- [:extract_text, :extract_words, :extract_tables, :extract_page_info, :render_pages] do
        assert_raise ArgumentError, message, fn ->
          apply(PdfExtractor, function, [@test_file_path, 0, opts])
        end
      end

      assert_raise ArgumentError, ~r/expected :repair to be a boolean/, fn ->
        PdfExtractor.extract_metadata(@test_file_path, repair: "yes")
      end
    end

    @tag :ghostscript
    test "reads the copy that Ghostscript writes" do
      opts = [repair: true, timeout: 60_000]

      assert {:ok, %{"Producer" => "Stirling-PDF" <> _}} = PdfExtractor.extract_metadata(@test_file_path)
      assert {:ok, %{"Producer" => "GPL Ghostscript" <> _}} = PdfExtractor.extract_metadata(@test_file_path, opts)

      assert PdfExtractor.extract_text(@test_file_path, @item_line, opts) == {:ok, %{0 => @item_text}}

      assert PdfExtractor.extract_text_from_binary(File.read!(@test_file_path), @item_line, opts) ==
               {:ok, %{0 => @item_text}}
    end

    @tag :ghostscript
    test "takes a preset and the path of Ghostscript" do
      opts = [repair: true, gs_path: System.find_executable("gs"), timeout: 60_000]

      for setting <- [:default, :prepress, :printer, :ebook, :screen] do
        assert {setting, PdfExtractor.extract_text(@test_file_path, @item_line, opts ++ [repair_setting: setting])} ==
                 {setting, {:ok, %{0 => @item_text}}}
      end
    end

    @tag :ghostscript
    test "repairs an encrypted file with its password" do
      opts = [repair: true, password: @encrypted_file_unlock, timeout: 60_000]

      assert PdfExtractor.extract_text(@encrypted_file_path, @item_line, opts) == {:ok, %{0 => @item_text}}
    end

    @tag :ghostscript
    test "renders and reads the tables of the repaired copy" do
      opts = [repair: true, timeout: 60_000]

      assert {:ok, %{0 => png}} = PdfExtractor.render_pages(@test_file_path, 0, opts ++ [width: 100])
      assert png_size(png) == {100, 130}

      assert {:ok, %{0 => [%{rows: [["Item", "Quantidade", "Avaliar", "Quantia"]]}]}} =
               PdfExtractor.extract_tables(@test_file_path, 0, opts)
    end
  end

  describe "strict metadata" do
    # The value of "Loop" is a list that holds itself, which cannot be read.
    @loop_pdf """
    %PDF-1.7
    1 0 obj <</Type /Catalog /Pages 2 0 R>> endobj
    2 0 obj <</Type /Pages /Kids [3 0 R] /Count 1>> endobj
    3 0 obj <</Type /Page /Parent 2 0 R /MediaBox [0 0 612 792]>> endobj
    5 0 obj [5 0 R] endobj
    6 0 obj <</Title (Hi) /Loop 5 0 R>> endobj
    trailer <</Root 1 0 R /Info 6 0 R>>
    %%EOF
    """

    test "a value that cannot be read is nil" do
      assert PdfExtractor.extract_metadata_from_binary(@loop_pdf) == {:ok, %{"Title" => "Hi", "Loop" => nil}}

      assert PdfExtractor.extract_metadata_from_binary(@loop_pdf, strict: false) ==
               {:ok, %{"Title" => "Hi", "Loop" => nil}}
    end

    test "strict: true returns an error for it", %{pid: pid} do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_metadata_from_binary(@loop_pdf, strict: true)
      assert Process.alive?(pid)
    end

    test "strict: true changes nothing for metadata that can be read" do
      assert {:ok, metadata} = PdfExtractor.extract_metadata(@test_file_path)
      assert PdfExtractor.extract_metadata(@test_file_path, strict: true) == {:ok, metadata}

      assert PdfExtractor.extract_metadata_from_binary(File.read!(@test_file_path), strict: true) ==
               {:ok, metadata}
    end

    test "raises for a value that is not a boolean, and for functions that do not take it" do
      assert_raise ArgumentError, ~r/expected :strict to be a boolean, got: 1/, fn ->
        PdfExtractor.extract_metadata(@test_file_path, strict: 1)
      end

      assert_raise ArgumentError, ~r/unknown keys \[:strict\]/, fn ->
        PdfExtractor.extract_text(@test_file_path, 0, strict: true)
      end
    end
  end

  describe "extract_page_info/3" do
    @page_info %{
      0 => %{
        width: 612.0,
        height: 792.0,
        rotation: 0,
        left: 0.0,
        top: 0.0,
        right: 612.0,
        bottom: 792.0
      },
      1 => %{
        width: 595.2756,
        height: 841.8898,
        rotation: 0,
        left: 0.0,
        top: 0.0,
        right: 595.2756,
        bottom: 841.8898
      }
    }

    # Hand-built: one page with "Top" and "Bottom" and /MediaBox [100 100 400 500].
    @offset_file_path "priv/fixtures/offset-media-box.pdf"

    test "extracts the size of all pages when no page numbers specified" do
      assert PdfExtractor.extract_page_info(@test_file_path) == {:ok, @page_info}
      assert PdfExtractor.extract_page_info(@test_file_path, []) == {:ok, @page_info}
    end

    test "gives the edges of a page that does not start at 0,0, which work as an area" do
      assert {:ok, %{0 => page}} = PdfExtractor.extract_page_info(@offset_file_path)

      assert page == %{
               width: 300.0,
               height: 400.0,
               rotation: 0,
               left: 100.0,
               top: -100.0,
               right: 400.0,
               bottom: 300.0
             }

      area = {page.left, page.top, page.right, page.bottom}

      assert PdfExtractor.extract_text(@offset_file_path, %{0 => area}) ==
               {:ok, %{0 => "Top\nBottom"}}
    end

    test "extracts the size of the requested pages" do
      assert PdfExtractor.extract_page_info(@test_file_path, 1) == {:ok, Map.take(@page_info, [1])}

      assert PdfExtractor.extract_page_info(@test_file_path, [1, 0]) == {:ok, @page_info}
    end

    test "pages outside the range are just ignored" do
      assert PdfExtractor.extract_page_info(@test_file_path, [999]) == {:ok, %{}}
    end

    test "returns error for areas since they do not apply", %{pid: pid} do
      assert {:error, %FunctionClauseError{}} =
               PdfExtractor.extract_page_info(@test_file_path, %{0 => {0, 0, 100, 100}})

      assert Process.alive?(pid)
    end

    test "returns error for non-existent file" do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_page_info("non_existent_file.pdf")
    end

    test "opens an encrypted file with its password" do
      assert PdfExtractor.extract_page_info(@encrypted_file_path, [], password: "secret") ==
               {:ok, @page_info}
    end
  end

  describe "extract_page_info_from_binary/3" do
    setup do
      [test_file_binary_content: File.read!(@test_file_path)]
    end

    test "extracts the same page info as the file based function", %{
      test_file_binary_content: test_file_binary_content
    } do
      assert PdfExtractor.extract_page_info_from_binary(test_file_binary_content) ==
               PdfExtractor.extract_page_info(@test_file_path)

      assert PdfExtractor.extract_page_info_from_binary(test_file_binary_content, 0) ==
               PdfExtractor.extract_page_info(@test_file_path, 0)
    end

    test "returns error for invalid binary without crashing the server", %{pid: pid} do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_page_info_from_binary("not a pdf")
      assert Process.alive?(pid)
    end
  end

  describe "render_pages/3" do
    test "renders all pages at 72 dpi when no page numbers or size specified" do
      assert {:ok, %{0 => page_0, 1 => page_1}} = PdfExtractor.render_pages(@test_file_path)

      assert png_size(page_0) == {612, 792}
      assert png_size(page_1) == {596, 842}
    end

    test "renders at the requested width or resolution" do
      assert {:ok, %{0 => png}} = PdfExtractor.render_pages(@test_file_path, 0, width: 200)
      assert png_size(png) == {200, 259}

      assert {:ok, %{0 => png}} = PdfExtractor.render_pages(@test_file_path, 0, resolution: 150)
      assert png_size(png) == {1275, 1651}

      assert {:ok, %{0 => png}} =
               PdfExtractor.render_pages(@test_file_path, 0, width: 200, antialias: true)

      assert png_size(png) == {200, 259}
    end

    test "renders whole pages exactly at the requested width" do
      assert wrong_widths(&PdfExtractor.render_pages(@test_file_path, 0, width: &1)) == []
      assert wrong_widths(&PdfExtractor.render_pages(@cropbox_file_path, 0, width: &1)) == []
    end

    test "renders areas exactly at the requested width" do
      for area <- [{0, 100, 612, 150}, {0, 100, 306, 150}] do
        assert wrong_widths(&PdfExtractor.render_pages(@test_file_path, %{0 => area}, width: &1)) == []
      end

      area = {100, 300, 250, 350}
      assert wrong_widths(&PdfExtractor.render_pages(@cropbox_file_path, %{0 => area}, width: &1)) == []
    end

    test "renders areas as wide as the visible page or wider exactly at the requested width" do
      # The size `extract_page_info/3` gives, which is wider than the CropBox.
      area = {0, 0, 612, 792}
      assert wrong_widths(&PdfExtractor.render_pages(@cropbox_file_path, %{0 => area}, width: &1)) == []

      # A little narrower than the page, which is 595.28 points wide.
      area = {0, 270, 595, 840}
      assert {:ok, %{1 => png}} = PdfExtractor.render_pages(@test_file_path, %{1 => area}, width: 2165)
      assert {2165, _height} = png_size(png)
    end

    test "keeps the proportions of the visible page and of areas" do
      assert {:ok, %{0 => png}} = PdfExtractor.render_pages(@cropbox_file_path, 0, width: 150)
      assert png_size(png) == {150, 200}

      assert {:ok, %{0 => png}} =
               PdfExtractor.render_pages(@test_file_path, %{0 => {0, 0, 300, 300}}, width: 200)

      assert png_size(png) == {200, 200}
    end

    test "honours the width when the CropBox is larger than the MediaBox" do
      # Same length as the original box, so the offsets in the file stay valid.
      pdf =
        @cropbox_file_path
        |> File.read!()
        |> String.replace("/CropBox [100 100 400 500]", "/CropBox [-90 -90 999 999]")

      assert {:ok, %{0 => png}} = PdfExtractor.render_pages_from_binary(pdf, 0, width: 306)
      assert png_size(png) == {306, 396}

      areas = %{0 => {0, 0, 306, 306}}
      assert {:ok, %{0 => png}} = PdfExtractor.render_pages_from_binary(pdf, areas, width: 100)
      assert png_size(png) == {100, 100}
    end

    test "renders only the requested areas" do
      areas = %{0 => {0, 180, 595, 260}, 1 => [{0, 0, 300, 400}, {0, 270, 595, 840}]}

      assert {:ok, %{0 => table, 1 => [top_left, bottom]}} =
               PdfExtractor.render_pages(@test_file_path, areas, width: 200)

      assert png_size(table) == {200, 26}
      assert png_size(top_left) == {200, 266}
      assert png_size(bottom) == {200, 192}
    end

    test "raises for invalid sizes" do
      assert_raise ArgumentError, ~r/cannot be given together/, fn ->
        PdfExtractor.render_pages(@test_file_path, 0, width: 200, resolution: 150)
      end

      assert_raise ArgumentError, ~r/expected :width to be a positive integer/, fn ->
        PdfExtractor.render_pages(@test_file_path, 0, width: 0)
      end

      assert_raise ArgumentError, ~r/expected :resolution to be a positive number/, fn ->
        PdfExtractor.render_pages(@test_file_path, 0, resolution: "150")
      end

      assert_raise ArgumentError, ~r/expected :antialias to be a boolean/, fn ->
        PdfExtractor.render_pages(@test_file_path, 0, antialias: 1)
      end
    end

    test "pages outside the range are just ignored" do
      assert PdfExtractor.render_pages(@test_file_path, [999]) == {:ok, %{}}
    end

    test "returns error for non-existent file" do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.render_pages("non_existent_file.pdf")
    end

    test "opens an encrypted file with its password" do
      assert {:ok, %{0 => png}} =
               PdfExtractor.render_pages(@encrypted_file_path, 0, width: 100, password: "secret")

      assert png_size(png) == {100, 130}
    end
  end

  describe "render height" do
    test "renders whole pages exactly at the requested height" do
      assert wrong_heights(&PdfExtractor.render_pages(@test_file_path, 0, height: &1)) == []
      assert wrong_heights(&PdfExtractor.render_pages(@cropbox_file_path, 0, height: &1)) == []
    end

    test "renders areas exactly at the requested height" do
      for area <- [{0, 100, 612, 150}, {0, 100, 306, 150}, {100, 0, 150, 792}, {100, 396, 150, 792}] do
        assert {area, wrong_heights(&PdfExtractor.render_pages(@test_file_path, %{0 => area}, height: &1))} ==
                 {area, []}
      end

      area = {100, 300, 250, 350}
      assert wrong_heights(&PdfExtractor.render_pages(@cropbox_file_path, %{0 => area}, height: &1)) == []
    end

    test "renders areas as tall as the visible page or taller exactly at the requested height" do
      # The size `extract_page_info/3` gives, which is taller than the CropBox.
      area = {0, 0, 612, 792}
      assert wrong_heights(&PdfExtractor.render_pages(@cropbox_file_path, %{0 => area}, height: &1)) == []
    end

    test "keeps the proportions of the visible page and of areas" do
      assert {:ok, %{0 => png}} = PdfExtractor.render_pages(@cropbox_file_path, 0, height: 200)
      assert png_size(png) == {150, 200}

      assert {:ok, %{0 => png}} =
               PdfExtractor.render_pages(@test_file_path, %{0 => {0, 0, 300, 300}}, height: 200)

      assert png_size(png) == {200, 200}

      assert {:ok, %{0 => png}} = PdfExtractor.render_pages(@test_file_path, 0, height: 792)
      assert png_size(png) == {612, 792}
    end

    test "gives the same image as the width that goes with it" do
      assert {:ok, %{0 => by_height}} = PdfExtractor.render_pages(@test_file_path, 0, height: 396)
      assert {:ok, %{0 => by_width}} = PdfExtractor.render_pages(@test_file_path, 0, width: 306)
      assert png_size(by_height) == png_size(by_width)
    end

    test "the binary version and a list of areas take the height" do
      content = File.read!(@test_file_path)
      areas = %{0 => [{0, 0, 612, 100}, {0, 100, 306, 300}]}

      assert {:ok, %{0 => [first, second]}} = PdfExtractor.render_pages_from_binary(content, areas, height: 50)
      assert png_size(first) == {306, 50}
      assert png_size(second) == {76, 50}
    end

    test "raises for more than one size, and for a height that is not a positive integer" do
      for {opts, message} <- [
            {[width: 100, height: 100], ":width and :height cannot be given together"},
            {[height: 100, resolution: 72], ":height and :resolution cannot be given together"},
            {[width: 100, resolution: 72], ":width and :resolution cannot be given together"},
            {[width: 1, height: 2, resolution: 3], ":width and :height and :resolution cannot be given together"}
          ] do
        assert_raise ArgumentError, message, fn -> PdfExtractor.render_pages(@test_file_path, 0, opts) end
      end

      for height <- [0, -5, 10.5, "100"] do
        assert_raise ArgumentError, ~r/expected :height to be a positive integer/, fn ->
          PdfExtractor.render_pages(@test_file_path, 0, height: height)
        end
      end

      assert {:ok, %{0 => _png}} = PdfExtractor.render_pages(@test_file_path, 0, height: nil, width: 50)
    end

    test "counts the full page for the pixel limit", %{pid: pid} do
      assert {:error, %Pythonx.Error{} = error} =
               PdfExtractor.render_pages(@test_file_path, %{0 => {0, 0, 612, 10}}, height: 1000)

      assert Exception.message(error) =~ "is over the limit of 50000000"
      assert Process.alive?(pid)
    end
  end

  describe "render_table_finder/3" do
    # pdfplumber draws the edges in red. Saving the image as 256 colors can shift a color a little.
    defp red?({red, green, blue}), do: red > 200 and green < 100 and blue < 100
    defp white?({red, green, blue}), do: red > 240 and green > 240 and blue > 240

    test "returns a PNG of the page, the same size as render_pages/3 gives" do
      assert {:ok, %{0 => finder}} = PdfExtractor.render_table_finder(@test_file_path, 0)
      assert {:ok, %{0 => plain}} = PdfExtractor.render_pages(@test_file_path, 0)

      assert png_size(finder) == {612, 792}
      assert png_size(finder) == png_size(plain)
      assert finder != plain
    end

    test "draws nothing on a page where the finder sees no edges" do
      pdf = build_pdf("BT /F1 12 Tf 72 700 Td (No table here) Tj ET\n", font: true)

      assert {:ok, %{0 => finder}} = PdfExtractor.render_table_finder_from_binary(pdf, 0)
      assert {:ok, %{0 => plain}} = PdfExtractor.render_pages_from_binary(pdf, 0)
      assert finder == plain
    end

    test "draws the edges that the settings give" do
      pdf = build_pdf("BT /F1 12 Tf 72 700 Td (No table here) Tj ET\n", font: true)

      lines = [
        vertical_strategy: :explicit,
        horizontal_strategy: :explicit,
        explicit_vertical_lines: [100, 200, 300],
        explicit_horizontal_lines: [300, 400]
      ]

      assert {:ok, %{0 => plain}} = PdfExtractor.render_pages_from_binary(pdf, 0)
      assert {:ok, %{0 => finder}} = PdfExtractor.render_table_finder_from_binary(pdf, 0, lines)
      assert finder != plain

      pixels = png_pixels(finder)
      # On the lines, and not beside them.
      for {x, y} <- [{100, 350}, {200, 350}, {300, 350}, {150, 300}, {250, 400}] do
        assert {x, y, red?(pixel_at(pixels, x, y))} == {x, y, true}
      end

      refute red?(pixel_at(pixels, 50, 350))
      refute red?(pixel_at(pixels, 350, 350))

      # The two cells of the table are filled in light blue. The page around them is white.
      for {x, y} <- [{150, 350}, {250, 350}] do
        assert {red, green, blue} = pixel_at(pixels, x, y)
        assert blue > red and blue > green
      end

      assert white?(pixel_at(pixels, 50, 50))
      assert white?(pixel_at(pixels, 350, 350))
    end

    test "the strategies change what is drawn" do
      area = %{0 => {0, 180, 612, 260}}

      assert {:ok, %{0 => lines}} = PdfExtractor.render_table_finder(@test_file_path, area)

      assert {:ok, %{0 => text}} =
               PdfExtractor.render_table_finder(@test_file_path, area,
                 vertical_strategy: :text,
                 horizontal_strategy: :text
               )

      assert png_size(lines) == {612, 80}
      assert png_size(text) == {612, 80}
      assert lines != text
    end

    test "takes the size options" do
      area = %{0 => {0, 180, 612, 260}}

      assert {:ok, %{0 => png}} = PdfExtractor.render_table_finder(@test_file_path, area, width: 1224)
      assert png_size(png) == {1224, 160}

      assert {:ok, %{0 => png}} = PdfExtractor.render_table_finder(@test_file_path, area, height: 40)
      assert png_size(png) == {306, 40}

      assert {:ok, %{0 => png}} =
               PdfExtractor.render_table_finder(@test_file_path, 0, resolution: 36, antialias: true)

      assert png_size(png) == {306, 396}
    end

    test "takes the options of extract_tables/3 as they are" do
      opts = [
        vertical_strategy: :explicit,
        horizontal_strategy: :explicit,
        explicit_vertical_lines: @column_lines,
        explicit_horizontal_lines: @row_lines,
        cells: true,
        text_layout: true,
        text_keep_blank_chars: true,
        snap_tolerance: 2,
        area_mode: :crop,
        dedupe_chars: true
      ]

      assert {:ok, %{0 => [_table]}} = PdfExtractor.extract_tables(@test_file_path, 0, opts)
      assert {:ok, %{0 => png}} = PdfExtractor.render_table_finder(@test_file_path, 0, opts)
      assert png_size(png) == {612, 792}
    end

    test "gives one image for each area, and reads an encrypted file" do
      areas = %{0 => [{0, 180, 612, 260}, {0, 300, 612, 380}]}
      opts = [password: @encrypted_file_unlock]

      assert {:ok, %{0 => [first, second]}} = PdfExtractor.render_table_finder(@encrypted_file_path, areas, opts)
      assert png_size(first) == {612, 80}
      assert png_size(second) == {612, 80}
      assert {:error, %Pythonx.Error{}} = PdfExtractor.render_table_finder(@encrypted_file_path, areas)
    end

    test "the binary version returns the same image" do
      content = File.read!(@test_file_path)
      opts = [vertical_strategy: :text, width: 300]

      assert {:ok, pages} = PdfExtractor.render_table_finder_from_binary(content, [0, 1], opts)
      assert PdfExtractor.render_table_finder(@test_file_path, [0, 1], opts) == {:ok, pages}
      assert Enum.sort(Map.keys(pages)) == [0, 1]
    end

    test "raises for invalid options" do
      for {opts, message} <- [
            {[width: 100, height: 100], ~r/:width and :height cannot be given together/},
            {[vertical_strategy: :explicit], ~r/expected :explicit_vertical_lines to have two or more positions/},
            {[vertical_strategy: :guess], ~r/expected :vertical_strategy to be one of/},
            {[snap_tolerance: -1], ~r/expected :snap_tolerance to be a number of zero or more/},
            {[antialias: 1], ~r/expected :antialias to be a boolean/},
            {[layout: true], ~r/unknown keys \[:layout\]/}
          ] do
        assert_raise ArgumentError, message, fn ->
          PdfExtractor.render_table_finder(@test_file_path, 0, opts)
        end
      end
    end
  end

  describe "extract_structure_tree/3" do
    @tagged_file_path "priv/fixtures/tagged.pdf"

    defp element(fields) do
      Map.merge(
        %{type: nil, id: nil, title: nil, lang: nil, alt_text: nil, actual_text: nil, mcids: [], children: []},
        Map.new(fields)
      )
    end

    test "returns the elements of each page as a tree" do
      first =
        element(
          type: "Document",
          children: [
            element(type: "H1", title: "Title", mcids: [0]),
            element(type: "P", mcids: [1]),
            element(type: "Figure", alt_text: "A blue box that stands for a chart", mcids: [2]),
            element(
              type: "Sect",
              children: [element(type: "P", lang: "en-GB", actual_text: "Costs did not change.", mcids: [3])]
            )
          ]
        )

      second =
        element(
          type: "Document",
          children: [element(type: "H2", id: "outlook", mcids: [0]), element(type: "P", mcids: [1])]
        )

      assert PdfExtractor.extract_structure_tree(@tagged_file_path) == {:ok, %{0 => [first], 1 => [second]}}
      assert PdfExtractor.extract_structure_tree(@tagged_file_path, 1) == {:ok, %{1 => [second]}}
      assert PdfExtractor.extract_structure_tree(@tagged_file_path, [1, 0]) == {:ok, %{0 => [first], 1 => [second]}}
    end

    test "the mcids lead to the characters and shapes of an element" do
      assert {:ok, %{0 => [document]}} = PdfExtractor.extract_structure_tree(@tagged_file_path, 0)
      assert {:ok, %{0 => chars}} = PdfExtractor.extract_chars(@tagged_file_path, 0)
      assert {:ok, %{0 => shapes}} = PdfExtractor.extract_shapes(@tagged_file_path, 0)

      text = fn element -> chars |> Enum.filter(&(&1.mcid in element.mcids)) |> Enum.map_join(& &1.text) end

      assert [heading, paragraph, figure, %{children: [last]}] = document.children
      assert text.(heading) == "Annual report"
      assert text.(paragraph) == "Sales grew in every region."
      assert text.(last) == "Costs stayed flat."
      assert text.(figure) == ""

      assert [%{type: :rect, mcid: 2, tag: "Figure", fill_color: [0.2, 0.4, 0.8]}] = shapes
      assert hd(figure.mcids) == hd(shapes).mcid

      # The page number at the foot is marked as an artifact, outside the tree.
      artifact = Enum.filter(chars, &(&1.tag == "Artifact"))
      assert Enum.map_join(artifact, & &1.text) == "Page 1"
      assert Enum.all?(artifact, &is_nil(&1.mcid))
    end

    test "a PDF without tags gives an empty list for each page" do
      assert PdfExtractor.extract_structure_tree(@test_file_path) == {:ok, %{0 => [], 1 => []}}
      assert PdfExtractor.extract_structure_tree(@book_file_path, 3) == {:ok, %{3 => []}}
    end

    test "skips pages that do not exist" do
      assert {:ok, pages} = PdfExtractor.extract_structure_tree(@tagged_file_path, [0, 7])
      assert Map.keys(pages) == [0]
    end

    test "the binary version returns the same tree" do
      content = File.read!(@tagged_file_path)

      assert {:ok, tree} = PdfExtractor.extract_structure_tree_from_binary(content)
      assert PdfExtractor.extract_structure_tree(@tagged_file_path) == {:ok, tree}
      assert {:ok, %{1 => [_document]}} = PdfExtractor.extract_structure_tree_from_binary(content, 1)
    end

    test "returns an error for a file that cannot be read", %{pid: pid} do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_structure_tree("priv/fixtures/missing.pdf")
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_structure_tree_from_binary("not a PDF")
      assert Process.alive?(pid)
    end

    test "does not take areas", %{pid: pid} do
      assert {:error, %FunctionClauseError{}} =
               PdfExtractor.extract_structure_tree(@tagged_file_path, %{0 => {0, 0, 100, 100}})

      assert Process.alive?(pid)

      assert_raise ArgumentError, ~r/unknown keys \[:area_mode\]/, fn ->
        PdfExtractor.extract_structure_tree(@tagged_file_path, 0, area_mode: :crop)
      end
    end
  end

  describe "render_pages_from_binary/3" do
    setup do
      [test_file_binary_content: File.read!(@test_file_path)]
    end

    test "renders the same images as the file based function", %{
      test_file_binary_content: test_file_binary_content
    } do
      assert PdfExtractor.render_pages_from_binary(test_file_binary_content, 0, width: 100) ==
               PdfExtractor.render_pages(@test_file_path, 0, width: 100)
    end

    test "returns error for invalid binary without crashing the server", %{pid: pid} do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.render_pages_from_binary("not a pdf")
      assert Process.alive?(pid)
    end
  end

  # PDFium is not thread-safe, so only one render may be inside it at a time.
  describe "rendering at the same time" do
    test "works from several servers, for files, binaries and areas" do
      content = File.read!(@test_file_path)
      area = %{0 => {0, 180, 595, 260}}

      renders = [
        &PdfExtractor.render_pages(@test_file_path, [], name: &1, timeout: 60_000),
        &PdfExtractor.render_pages(@test_file_path, area, name: &1, timeout: 60_000),
        &PdfExtractor.render_pages_from_binary(content, [], name: &1, timeout: 60_000),
        &PdfExtractor.render_pages_from_binary(content, area, name: &1, timeout: 60_000)
      ]

      jobs =
        for {render, index} <- Enum.with_index(renders) do
          name = :"render_server_#{index}"
          start_supervised!({PdfExtractor, name: name}, id: name)
          fn -> render.(name) end
        end

      assert_one_at_a_time(jobs)
    end

    test "works from several processes without a server" do
      options = %{width: nil, resolution: nil, antialias: false, password: nil}
      job = fn -> PdfExtractor.PdfPlumber.render_pages(@test_file_path, [], options) end

      assert_one_at_a_time(List.duplicate(job, 4))
    end

    test "leaves no PDFium document open after an error" do
      # The error keeps the Python traceback alive. A document in it would be
      # closed later, while another server may be rendering.
      assert {:error, %Pythonx.Error{} = error} =
               PdfExtractor.render_pages(@test_file_path, 0, width: 1_000_000_000)

      {open_documents, _globals} =
        Pythonx.eval(
          """
          import gc
          import pypdfium2
          sum(isinstance(value, pypdfium2.PdfDocument) for value in gc.get_objects())
          """,
          %{}
        )

      assert Pythonx.decode(open_documents) == 0
      assert Exception.message(error) =~ "Error"
    end

    # Renders that overlap in PDFium fail only now and then, so this counts them
    # instead. The sleep lets every waiting render in if nothing holds it back.
    defp assert_one_at_a_time(jobs) do
      expected = Enum.map(jobs, & &1.())

      {_result, globals} =
        Pythonx.eval(
          """
          import time
          from pdfplumber import display

          original = display.get_page_image
          inside = []
          overlaps = []

          def get_page_image(*args, **kwargs):
              inside.append(1)
              try:
                  time.sleep(0.02)
                  overlaps.append(len(inside) - 1)
                  return original(*args, **kwargs)
              finally:
                  inside.pop()

          display.get_page_image = get_page_image
          """,
          %{}
        )

      on_exit(fn -> Pythonx.eval("display.get_page_image = original", globals) end)

      results =
        jobs
        |> Enum.flat_map(&List.duplicate(&1, 3))
        |> Enum.map(&Task.async/1)
        |> Task.await_many(60_000)

      overlaps = Pythonx.decode(globals["overlaps"])
      assert length(overlaps) >= 3 * length(jobs)
      assert Enum.all?(overlaps, &(&1 == 0))
      assert results == Enum.flat_map(expected, &List.duplicate(&1, 3))
    end
  end

  describe "password option" do
    test "returns error for an encrypted file without the right password" do
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_text(@encrypted_file_path)

      assert {:error, %Pythonx.Error{}} =
               PdfExtractor.extract_text(@encrypted_file_path, [], password: "wrong")

      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_words(@encrypted_file_path)
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_tables(@encrypted_file_path)
      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_metadata(@encrypted_file_path)
    end

    test "opens an encrypted file with its password" do
      assert PdfExtractor.extract_text(@encrypted_file_path, [], password: "secret") ==
               {:ok, @test_file_content}

      assert PdfExtractor.extract_words(@encrypted_file_path, 0, password: "secret") ==
               PdfExtractor.extract_words(@test_file_path, 0)

      assert PdfExtractor.extract_tables(@encrypted_file_path, [], password: "secret") ==
               PdfExtractor.extract_tables(@test_file_path)

      assert {:ok, %{"Producer" => _}} =
               PdfExtractor.extract_metadata(@encrypted_file_path, password: "secret")
    end

    test "opens encrypted binary data with its password" do
      content = File.read!(@encrypted_file_path)

      assert {:error, %Pythonx.Error{}} = PdfExtractor.extract_text_from_binary(content)

      assert PdfExtractor.extract_text_from_binary(content, [], password: "secret") ==
               {:ok, @test_file_content}

      assert PdfExtractor.extract_words_from_binary(content, 0, password: "secret") ==
               PdfExtractor.extract_words(@test_file_path, 0)

      assert PdfExtractor.extract_tables_from_binary(content, [], password: "secret") ==
               PdfExtractor.extract_tables(@test_file_path)

      assert {:ok, %{"Producer" => _}} =
               PdfExtractor.extract_metadata_from_binary(content, password: "secret")
    end

    test "is ignored for files that are not encrypted" do
      assert PdfExtractor.extract_text(@test_file_path, [], password: "anything") ==
               {:ok, @test_file_content}
    end

    test "raises when password is not a string" do
      assert_raise ArgumentError, ~r/expected :password to be a string or nil/, fn ->
        PdfExtractor.extract_text(@test_file_path, [], password: :secret)
      end
    end

    test "does not show in the exit reason of a call" do
      for call <- [
            &PdfExtractor.extract_text("a.pdf", [], &1),
            &PdfExtractor.extract_text_from_binary("%PDF", [], &1),
            &PdfExtractor.extract_words("a.pdf", [], &1),
            &PdfExtractor.extract_words_from_binary("%PDF", [], &1),
            &PdfExtractor.extract_tables("a.pdf", [], &1),
            &PdfExtractor.extract_tables_from_binary("%PDF", [], &1),
            &PdfExtractor.extract_page_info("a.pdf", [], &1),
            &PdfExtractor.extract_page_info_from_binary("%PDF", [], &1),
            &PdfExtractor.render_pages("a.pdf", [], &1),
            &PdfExtractor.render_pages_from_binary("%PDF", [], &1),
            &PdfExtractor.extract_metadata("a.pdf", &1),
            &PdfExtractor.extract_metadata_from_binary("%PDF", &1)
          ] do
        reason = catch_exit(call.(name: :not_running, password: @fake_password))

        assert {:noproc, _} = reason
        refute inspect(reason) =~ @fake_password
        refute Exception.format_exit(reason) =~ @fake_password
      end
    end

    test "does not show in the request, which a crash log of the server prints" do
      test_pid = self()

      caller =
        spawn(fn -> PdfExtractor.extract_metadata("a.pdf", name: test_pid, password: @fake_password) end)

      assert_receive {:"$gen_call", {^caller, _}, request}
      Process.exit(caller, :kill)

      refute inspect(request) =~ @fake_password
      refute to_string(:io_lib.format("~p", [request])) =~ @fake_password
    end

    test "does not show in the errors about the options" do
      for {opts, message} <- [
            {[password: @fake_password, timeot: 1], ~r/^unknown keys \[:timeot\]/},
            {[pasword: @fake_password], ~r/^unknown keys \[:pasword\], the allowed keys are: .*:password/},
            {[password: nil, password: @fake_password], ~r/^duplicate keys \[:password\]/},
            {%{password: @fake_password}, ~r/^expected the options to be a keyword list$/}
          ] do
        {error, stacktrace} =
          try do
            PdfExtractor.extract_text(@test_file_path, [], opts)
          rescue
            error -> {error, __STACKTRACE__}
          end

        assert %ArgumentError{} = error
        assert error.message =~ message
        refute Exception.format(:error, error, stacktrace) =~ @fake_password
      end
    end

    test "does not show in the error when it has characters the PDF cannot use" do
      # The encryption of this file allows only Latin-1 passwords. The second one is not valid UTF-8.
      for password <- [@fake_password <> "€", @fake_password <> <<0xE9>>] do
        assert {:error, %Pythonx.Error{} = error} =
                 PdfExtractor.extract_metadata(@encrypted_file_path, password: password)

        assert Exception.message(error) =~ "the password has characters that this PDF cannot use"
        refute inspect(error) =~ @fake_password
        refute Exception.message(error) =~ @fake_password
      end
    end

    test "does not show in the error about its type" do
      error =
        assert_raise ArgumentError, fn ->
          PdfExtractor.extract_text(@test_file_path, [], password: String.to_charlist(@fake_password))
        end

      assert error.message == "expected :password to be a string or nil"
    end
  end

  describe "server" do
    test "returns an error and stays up when the call to Python exits", %{pid: pid} do
      # Pythonx pings its Janitor after each eval and exits when no answer comes in 5 seconds.
      :sys.suspend(Pythonx.Janitor)
      on_exit(fn -> :sys.resume(Pythonx.Janitor) end)

      assert {:error, %RuntimeError{message: message}} =
               PdfExtractor.extract_metadata(@test_file_path, timeout: 30_000)

      assert message =~ "Pythonx.Janitor"
      assert message =~ "time out"

      :sys.resume(Pythonx.Janitor)
      assert {:ok, %{}} = PdfExtractor.extract_metadata(@test_file_path)
      assert Process.whereis(PdfExtractor) == pid
    end

    test "skips requests whose caller already gave up", %{pid: pid} do
      other_path = "priv/fixtures/frankenstein-mary-shelley.pdf"
      trace_python_calls(pid)
      :sys.suspend(pid)

      assert {:timeout, _} = catch_exit(PdfExtractor.extract_metadata(@test_file_path, timeout: 10))

      :sys.resume(pid)
      # The next call is answered after the queue is done with the one that timed out.
      assert {:ok, %{}} = PdfExtractor.extract_metadata(other_path)

      assert_receive {:trace, ^pid, :call, {_, :extract_metadata, [^other_path, _]}}
      refute_received {:trace, ^pid, :call, {_, :extract_metadata, [@test_file_path, _]}}
    end

    test "skips requests whose caller died", %{pid: pid} do
      other_path = "priv/fixtures/frankenstein-mary-shelley.pdf"
      trace_python_calls(pid)
      :sys.suspend(pid)

      {caller, monitor} =
        spawn_monitor(fn -> PdfExtractor.extract_metadata(@test_file_path, timeout: :infinity) end)

      Process.sleep(50)
      assert {:message_queue_len, 1} = Process.info(pid, :message_queue_len)
      Process.exit(caller, :kill)
      assert_receive {:DOWN, ^monitor, _, _, _}

      :sys.resume(pid)
      assert {:ok, %{}} = PdfExtractor.extract_metadata(other_path)

      assert_receive {:trace, ^pid, :call, {_, :extract_metadata, [^other_path, _]}}
      refute_received {:trace, ^pid, :call, {_, :extract_metadata, [@test_file_path, _]}}
    end

    test "answers requests from nodes that run version 0.11.0", %{pid: pid} do
      # They send no deadline and the password as it is.
      request = {:extract_metadata, [@test_file_path, %{password: nil}]}

      assert {:ok, %{}} = GenServer.call(pid, request)
      assert Process.alive?(pid)
    end

    test "answers requests that wait in the queue without a time limit", %{pid: pid} do
      :sys.suspend(pid)

      task =
        Task.async(fn -> PdfExtractor.extract_metadata(@test_file_path, timeout: :infinity) end)

      Process.sleep(50)
      :sys.resume(pid)

      assert {:ok, %{}} = Task.await(task)
    end

    test "does not compare the deadline of a caller on another node" do
      # A pid of the node `a@b`, in the external term format. Each node has its own clock, so this
      # deadline means nothing here.
      remote_pid =
        :erlang.binary_to_term(<<131, 88, 119, 3, "a@b", 1::32, 0::32, 1::32>>)

      past = System.monotonic_time(:millisecond) - 1_000
      request = {:extract_metadata, [@test_file_path, %{password: fn -> nil end}], past}

      assert {:reply, {:ok, %{}}, []} =
               PdfExtractor.handle_call(request, {remote_pid, make_ref()}, [])

      assert {:noreply, []} = PdfExtractor.handle_call(request, {self(), make_ref()}, [])
    end
  end

  # A server linked to the test dies with it, but a moment later. Without this, the next test can
  # start while the name is still taken.
  defp stop_on_exit(pid) do
    on_exit(fn ->
      monitor = Process.monitor(pid)
      Process.exit(pid, :kill)
      assert_receive {:DOWN, ^monitor, _, _, _}
    end)
  end

  # Sends a message to the test for each call the server makes to the Python bridge.
  defp trace_python_calls(server) do
    :erlang.trace_pattern({PdfExtractor.PdfPlumber, :_, :_}, true, [])
    :erlang.trace(server, true, [:call])
    on_exit(fn -> :erlang.trace_pattern({PdfExtractor.PdfPlumber, :_, :_}, false, []) end)
  end

  describe "memory" do
    # These tests ask Python what it still holds instead of reading the memory of the
    # process, which changes with the allocator and the machine.

    test "leaves no binary in Python variables or open streams after the call" do
      # Bytes after the end of a PDF are ignored, so they can mark the copy of each call.
      pdf = File.read!(@test_file_path)
      area_off_page = %{0 => {5000, 5000, 6000, 6000}}

      calls = [
        {"text", &PdfExtractor.extract_text_from_binary/1, pdf, :ok},
        {"words", &PdfExtractor.extract_words_from_binary/1, pdf, :ok},
        {"tables", &PdfExtractor.extract_tables_from_binary/1, pdf, :ok},
        {"page info", &PdfExtractor.extract_page_info_from_binary/1, pdf, :ok},
        {"render", &PdfExtractor.render_pages_from_binary/1, pdf, :ok},
        {"metadata", &PdfExtractor.extract_metadata_from_binary/1, pdf, :ok},
        {"bad area", &PdfExtractor.extract_text_from_binary(&1, area_off_page), pdf, :error},
        {"not a pdf", &PdfExtractor.extract_text_from_binary/1, "not a pdf", :error}
      ]

      # Without this, Python may collect the old copies by chance and hide a leak.
      python!("import gc; gc.disable()")
      on_exit(fn -> python!("import gc; gc.enable()") end)

      for {name, call, content, status} <- calls do
        marker = "\n%memory test: #{name}"
        # Keep the result: an error holds the Python frames it passed through.
        result = call.(content <> marker)

        assert elem(result, 0) == status
        assert {name, copies_in_python(marker)} == {name, 0}
        assert elem(result, 0) == status
      end
    end

    test "holds the parsed objects of one page at a time" do
      file = "priv/fixtures/frankenstein-mary-shelley.pdf"
      # The first call also allocates what Python keeps for good, such as modules.
      assert {:ok, _} = PdfExtractor.extract_text(file, 5)

      one_page = python_peak(fn -> PdfExtractor.extract_text(file, 5, timeout: 60_000) end)
      six_pages = python_peak(fn -> PdfExtractor.extract_text(file, Enum.to_list(5..10), timeout: 60_000) end)

      # Six pages took 3.2 times the memory of one page when all were kept.
      assert six_pages < one_page * 2
    end
  end

  defp python!(code, globals \\ %{}) do
    {result, _globals} = Pythonx.eval(code, globals)
    result && Pythonx.decode(result)
  end

  # Counts the variables and open streams in Python that hold a binary with this ending.
  defp copies_in_python(marker) do
    python!(
      """
      import gc
      from io import BytesIO

      def holds(obj):
          if isinstance(obj, BytesIO):
              return not obj.closed and obj.getvalue().endswith(marker)
          if type(obj) is dict:
              return any(type(v) is bytes and v is not marker and v.endswith(marker) for v in list(obj.values()))
          return False

      sum(1 for obj in gc.get_objects() if holds(obj))
      """,
      %{"marker" => marker}
    )
  end

  # The most bytes Python had allocated at once while `fun` ran.
  defp python_peak(fun) do
    python!("import gc, tracemalloc; gc.collect(); tracemalloc.start()")
    assert {:ok, _} = fun.()

    python!("""
    import tracemalloc
    peak = tracemalloc.get_traced_memory()[1]
    tracemalloc.stop()
    peak
    """)
  end

  # Rounding errors show up only at some widths. Without care, 21, 63 and 84 come out one pixel too
  # wide on the fixtures, and 28, 49 and 56 one pixel too narrow.
  defp wrong_heights(render) do
    for height <- 21..119//7,
        {:ok, %{0 => png}} = render.(height),
        {_width, actual} = png_size(png),
        actual != height,
        do: {height, actual}
  end

  defp wrong_widths(render) do
    for width <- 21..119//7,
        {:ok, %{0 => png}} = render.(width),
        {actual, _height} = png_size(png),
        actual != width,
        do: {width, actual}
  end

  describe "max_pixels limit" do
    test "returns an error for a page that is too large, without drawing it", %{pid: pid} do
      pdf = build_pdf("", media_box: "0 0 14400 14400")

      assert {:error, %Pythonx.Error{} = error} = PdfExtractor.render_pages_from_binary(pdf)
      assert Exception.message(error) =~ "14400 x 14400 pixels is over the limit of 50000000"
      assert Process.alive?(pid)
    end

    test "counts the full page when only a small area is requested" do
      assert {:error, %Pythonx.Error{} = error} =
               PdfExtractor.render_pages(@test_file_path, %{0 => {0, 0, 10, 10}}, width: 400)

      assert Exception.message(error) =~ "24480 x 31680 pixels is over the limit"
    end

    test "can be changed in the application config" do
      put_config(:max_pixels, 612 * 792)
      assert {:ok, %{0 => _png}} = PdfExtractor.render_pages(@test_file_path, 0)

      put_config(:max_pixels, 612 * 792 - 1)
      assert {:error, %Pythonx.Error{}} = PdfExtractor.render_pages(@test_file_path, 0)
    end
  end

  test "other Python code can still pass the rotation to pypdfium2 by position" do
    assert {:ok, _} = PdfExtractor.extract_metadata(@test_file_path)

    {size, _globals} =
      Pythonx.eval(
        """
        import pypdfium2
        pypdfium2.PdfDocument(path.decode())[0].render(1, 90).to_pil().size
        """,
        %{"path" => @test_file_path}
      )

    assert Pythonx.decode(size) == {792, 612}
  end

  describe "max_stream_bytes limit" do
    test "returns an error for a stream that unpacks to more than the default", %{pid: pid} do
      # 101 MB of spaces, packed twice, make a PDF smaller than 2 KB.
      pdf =
        " "
        |> String.duplicate(101_000_000)
        |> :zlib.compress()
        |> :zlib.compress()
        |> build_pdf(filter: "/FlateDecode /FlateDecode")

      assert byte_size(pdf) < 2_000
      assert {:error, %Pythonx.Error{} = error} = PdfExtractor.extract_text_from_binary(pdf)
      assert Exception.message(error) =~ "stream is over the limit of 100000000 bytes"
      assert Process.alive?(pid)
    end

    # Each of these unpacks to 1000 spaces.
    for {filter, data} <- [
          {"/FlateDecode", :zlib.compress(String.duplicate(" ", 1000))},
          {"/RunLengthDecode", String.duplicate(<<157, " ">>, 10) <> <<128>>},
          # Code 256 clears the table, 32 is a space and 257 ends the data.
          {"/LZWDecode", for(_ <- 1..1000, into: <<>>, do: <<256::9, 32::9>>) <> <<257::9, 0::7>>}
        ] do
      test "applies to #{filter} and can be changed in the application config" do
        pdf = build_pdf(unquote(data), filter: unquote(filter))

        put_config(:max_stream_bytes, 1000)
        assert PdfExtractor.extract_text_from_binary(pdf) == {:ok, %{0 => ""}}

        put_config(:max_stream_bytes, 999)
        assert {:error, %Pythonx.Error{} = error} = PdfExtractor.extract_text_from_binary(pdf)
        assert Exception.message(error) =~ "stream is over the limit of 999 bytes"
      end
    end

    test "errors do not keep the unpacked data in memory" do
      put_config(:max_stream_bytes, 100_000)
      run_length = String.duplicate(<<129, " ">>, 2000)

      for {filter, data} <- [
            {"/FlateDecode", :zlib.compress(String.duplicate(" ", 200_000))},
            {"/FlateDecode /RunLengthDecode", :zlib.compress(run_length)}
          ] do
        pdf = build_pdf(data, filter: filter)
        assert {:error, %Pythonx.Error{value: value}} = PdfExtractor.extract_text_from_binary(pdf)

        # The largest binary that the frames of the Python error still hold.
        {largest, _globals} =
          Pythonx.eval(
            """
            import traceback

            sizes = [0]
            while error is not None:
                for frame, _line in traceback.walk_tb(error.__traceback__):
                    sizes += [len(v) for v in frame.f_locals.values() if isinstance(v, (bytes, bytearray))]
                error = error.__context__
            max(sizes)
            """,
            %{"error" => value}
          )

        assert Pythonx.decode(largest) < 1000
      end
    end

    test "still reads a stream that is cut short" do
      data = :zlib.compress("BT ET")
      pdf = build_pdf(binary_part(data, 0, byte_size(data) - 4), filter: "/FlateDecode")

      assert PdfExtractor.extract_text_from_binary(pdf) == {:ok, %{0 => ""}}
    end
  end

  # A decoder reserves memory for a whole row, so a tiny file can ask for gigabytes.
  test "returns an error for a stream that declares very wide rows" do
    for {filter, params, data} <- [
          {"/FlateDecode", "/Predictor 12 /Columns 2000000", :zlib.compress(<<0, 0>>)},
          {"/FlateDecode", "/Predictor 12 /Colors 0 /Columns 2000000", :zlib.compress(<<0, 0>>)},
          {"/CCITTFaxDecode", "/K -1 /Columns 2000000", <<0, 0>>}
        ] do
      pdf = build_pdf(data, filter: filter, params: params)
      assert {:error, %Pythonx.Error{} = error} = PdfExtractor.extract_text_from_binary(pdf)
      assert Exception.message(error) =~ "row of 2000000 values is over the limit of 1000000"
    end
  end

  test "returns an error when a limit in the application config is not a positive integer" do
    for key <- [:max_pixels, :max_stream_bytes], value <- [0, nil, "100"] do
      put_config(key, value)
      assert {:error, %ArgumentError{message: message}} = PdfExtractor.extract_metadata(@test_file_path)
      assert message =~ "expected #{inspect(key)} to be a positive integer"
      Application.delete_env(:pdf_extractor, key)
    end
  end

  defp put_config(key, value) do
    Application.put_env(:pdf_extractor, key, value)
    on_exit(fn -> Application.delete_env(:pdf_extractor, key) end)
  end

  # A PDF of one page that has `content` as its content stream. It has no xref
  # table: pdfminer and pdfium find the objects without it. pdfminer then reads
  # up to "endstream", so nothing may come between it and the content.
  defp build_pdf(content, opts) do
    media_box = Keyword.get(opts, :media_box, "0 0 612 792")
    annots = Keyword.get(opts, :annots, "")

    resources =
      if opts[:font], do: "<</Font <</F1 <</Type /Font /Subtype /Type1 /BaseFont /Helvetica>>>>>>", else: "<<>>"

    filter = Keyword.get(opts, :filter, "")
    params = Keyword.get(opts, :params, "")

    """
    %PDF-1.7
    1 0 obj <</Type /Catalog /Pages 2 0 R>> endobj
    2 0 obj <</Type /Pages /Kids [3 0 R] /Count 1>> endobj
    3 0 obj <</Type /Page /Parent 2 0 R /MediaBox [#{media_box}] /Contents 4 0 R /Resources #{resources} /Annots [#{annots}]>> endobj
    4 0 obj <</Filter [#{filter}] /DecodeParms <<#{params}>> /Length #{byte_size(content)}>>
    stream
    """ <> content <> "endstream endobj\ntrailer <</Root 1 0 R>>\n%%EOF\n"
  end

  # The pixels of a PNG as rows of `{red, green, blue}`. It reads what pdfplumber writes: 8 bits
  # for each pixel, as an index into a palette, with no interlacing.
  defp png_pixels(<<0x89, "PNG\r\n\x1a\n", chunks::binary>>) do
    chunks = png_chunks(chunks)
    <<width::32, _height::32, 8, 3, 0, 0, 0>> = Keyword.fetch!(chunks, :IHDR)
    colors = for <<red, green, blue <- Keyword.fetch!(chunks, :PLTE)>>, do: {red, green, blue}
    palette = List.to_tuple(colors)
    data = chunks |> Keyword.get_values(:IDAT) |> IO.iodata_to_binary() |> :zlib.uncompress()
    # Each row starts with the byte that names its filter.
    row_size = width + 1
    lines = for start <- 0..(byte_size(data) - row_size)//row_size, do: binary_part(data, start, row_size)

    {rows, _last} =
      Enum.map_reduce(lines, :binary.copy(<<0>>, width), fn <<filter, line::binary>>, above ->
        row = png_unfilter(filter, line, above)
        {row, row}
      end)

    Enum.map(rows, fn row -> for <<index <- row>>, do: elem(palette, index) end)
  end

  defp png_chunks(<<length::32, type::binary-size(4), data::binary-size(length), _crc::32, rest::binary>>) do
    [{String.to_atom(type), data} | png_chunks(rest)]
  end

  defp png_chunks(<<>>), do: []

  # One byte for each pixel, so the pixel to the left is the byte before.
  defp png_unfilter(0, line, _above), do: line

  defp png_unfilter(filter, line, above) do
    {bytes, _left} =
      line
      |> :binary.bin_to_list()
      |> Enum.zip(:binary.bin_to_list(above))
      |> Enum.zip([0 | :binary.bin_to_list(above)])
      |> Enum.map_reduce(0, fn {{byte, up}, up_left}, left ->
        value = rem(byte + png_predict(filter, left, up, up_left), 256)
        {value, value}
      end)

    :binary.list_to_bin(bytes)
  end

  defp png_predict(1, left, _up, _up_left), do: left
  defp png_predict(2, _left, up, _up_left), do: up
  defp png_predict(3, left, up, _up_left), do: div(left + up, 2)

  defp png_predict(4, left, up, up_left) do
    estimate = left + up - up_left
    Enum.min_by([left, up, up_left], &abs(estimate - &1))
  end

  defp pixel_at(rows, x, y), do: rows |> Enum.at(y) |> Enum.at(x)

  # Width and height from the IHDR chunk that follows the 8 byte PNG signature.
  defp png_size(<<0x89, "PNG\r\n\x1a\n", _length::32, "IHDR", width::32, height::32, _::binary>>) do
    {width, height}
  end
end
