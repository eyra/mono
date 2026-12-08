defmodule Systems.Storage.FilenameTest do
  use ExUnit.Case, async: true

  alias Systems.Storage.Filename

  @real_key "1761568123456-it's (a), b/c: {d} é"

  describe "generate/1" do
    test "keeps the characters real donation keys contain" do
      identifier = [[:assignment, 31], [:source, "whatsapp group chat"], [:key, @real_key]]

      assert "assignment=31_source=whatsapp group chat_key=#{@real_key}.json" ==
               Filename.generate(identifier)
    end

    test "skips parts that are nil or empty" do
      assert "assignment=1_key=k.json" =
               Filename.generate([[:assignment, 1], [:task, nil], [:source, ""], [:key, "k"]])
    end
  end

  describe "generate_unique/1" do
    test "gives each call its own name, also within the same millisecond" do
      identifier = [[:assignment, 1], [:task, 2], [:participant, "preview"]]

      names = for _ <- 1..1000, do: Filename.generate_unique(identifier)

      assert length(Enum.uniq(names)) == 1000
    end
  end

  describe "valid_identifier?/1" do
    test "accepts the characters real donation keys contain" do
      assert Filename.valid_identifier?([[:key, @real_key]])
    end

    test "accepts integer and nil values" do
      assert Filename.valid_identifier?([[:assignment, 1], [:task, nil]])
    end

    test "rejects a carriage return" do
      refute Filename.valid_identifier?([[:key, "k\rx"]])
    end

    test "rejects a line feed" do
      refute Filename.valid_identifier?([[:key, "k\nx"]])
    end

    test "rejects a NUL byte" do
      refute Filename.valid_identifier?([[:key, "k\0x"]])
    end

    test "rejects a tab" do
      refute Filename.valid_identifier?([[:key, "k\tx"]])
    end

    test "rejects DEL" do
      refute Filename.valid_identifier?([[:key, "k\x7Fx"]])
    end

    test "rejects a list" do
      refute Filename.valid_identifier?([[:task, [13, 10]]])
    end

    test "rejects a map" do
      refute Filename.valid_identifier?([[:task, %{"a" => 1}]])
    end

    test "rejects an atom" do
      refute Filename.valid_identifier?([[:source, :tiktok]])
    end

    test "rejects a control character in any part" do
      refute Filename.valid_identifier?([[:assignment, 1], [:participant, "p\n"], [:key, "k"]])
    end

    test "rejects = in a task or source, which would let it pose as another part" do
      refute Filename.valid_identifier?([[:task, "1_participant=victim"], [:key, "k"]])
      refute Filename.valid_identifier?([[:source, "g_key=k"], [:key, "k"]])
    end

    test "accepts = in the key, the last part" do
      assert Filename.valid_identifier?([[:task, "1"], [:key, "k?x=1"]])
      assert Filename.valid_identifier?([["key", "k?x=1"]])
    end
  end

  describe "url_segment/1" do
    test "keeps the separators of a generated filename" do
      assert "assignment=1_key=k.json" = Filename.url_segment("assignment=1_key=k.json")
    end

    test "decodes back to the filename when it has no slashes" do
      filename = "key=it's (a), c: {d} é.json"
      assert filename == filename |> Filename.url_segment() |> URI.decode()
    end

    test "encodes a space" do
      assert "a%20b" = Filename.url_segment("a b")
    end

    test "replaces a slash" do
      assert "key=.._.._x.json" = Filename.url_segment("key=../../x.json")
    end

    test "replaces a backslash" do
      assert "key=.._x.json" = Filename.url_segment("key=..\\x.json")
    end

    test "encodes a question mark" do
      assert "a%3Fb" = Filename.url_segment("a?b")
    end

    test "encodes a hash" do
      assert "a%23b" = Filename.url_segment("a#b")
    end

    test "encodes a percent sign" do
      assert "a%25b" = Filename.url_segment("a%b")
    end

    test "encodes line breaks" do
      assert "a%0D%0Ab" = Filename.url_segment("a\r\nb")
    end
  end
end
