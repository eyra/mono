defmodule Systems.Alliance.ToolModelTest do
  use Mica.DataCase, async: true

  alias Systems.{
    Alliance
  }

  describe "validate_url" do
    for url <-
          [
            Faker.Internet.url(),
            "https://example.org/test?a={var}",
            "https://example.org/test?a={first}&b={second}",
            "https://example.org/test?a=some-NoN-v4r1a8l3"
          ] do
      test "allow #{url}" do
        changeset =
          Alliance.ToolModel.changeset(%Alliance.ToolModel{}, :auto_save, %{
            url: unquote(url)
          })

        assert changeset.valid?, changeset.errors
      end
    end

    for url <- [
          "http://example.org/alliance?a={param",
          "http://example.org/alliance?b={var with space}",
          "http://example.org/alliance?c={var-with-dash}",
          "http://example.org/alliance?d={unclosed&other={var}"
        ] do
      test "disallow URL: #{url}" do
        changeset =
          Alliance.ToolModel.changeset(%Alliance.ToolModel{}, :auto_save, %{
            url: unquote(url)
          })

        refute changeset.valid?
      end
    end
  end

  describe "prepare_alliance_url" do
    test "URL without params stays the same" do
      assert Alliance.ToolModel.prepare_url("http://example.org/test?a=b", %{}) ==
               "http://example.org/test?a=b"
    end

    test "URL with param has replacement" do
      assert Alliance.ToolModel.prepare_url(
               "http://example.org/test?participant={participantId}",
               %{
                 "participantId" => 123
               }
             ) ==
               "http://example.org/test?participant=123"
    end
  end

  describe "ready?/1 and the Alliance" do
    test "a link is ready with a URL" do
      assert Alliance.ToolModel.ready?(%Alliance.ToolModel{url: "https://example.org/survey"})
    end

    test "a link isn't ready without a URL" do
      refute Alliance.ToolModel.ready?(%Alliance.ToolModel{})
    end

    test "a task at an Alliance is ready with a questionnaire ID, without a URL" do
      assert Alliance.ToolModel.ready?(%Alliance.ToolModel{
               alliance_id: 1,
               questionnaire_id: "sel1"
             })
    end

    test "a task at an Alliance isn't ready without a questionnaire ID" do
      refute Alliance.ToolModel.ready?(%Alliance.ToolModel{
               alliance_id: 1,
               url: "https://example.org/survey"
             })
    end

    test "the CMS form can't set the Alliance" do
      changeset =
        Alliance.ToolModel.changeset(%Alliance.ToolModel{}, :auto_save, %{alliance_id: 1})

      refute Ecto.Changeset.changed?(changeset, :alliance_id)
    end

    test "the CMS form sets a task's questionnaire ID at an Alliance, not its URL" do
      changeset =
        Alliance.ToolModel.changeset(%Alliance.ToolModel{alliance_id: 1}, :auto_save, %{
          alliance_id: 2,
          questionnaire_id: "sel1",
          url: "https://example.org/survey"
        })

      assert changeset.changes == %{questionnaire_id: "sel1"}
    end

    test "the CMS form sets a link's URL, not a questionnaire ID" do
      changeset =
        Alliance.ToolModel.changeset(%Alliance.ToolModel{}, :auto_save, %{
          questionnaire_id: "sel1",
          url: "https://example.org/survey"
        })

      assert changeset.changes == %{url: "https://example.org/survey"}
    end

    test "a task at an Alliance without a questionnaire ID isn't ready" do
      changeset =
        %Alliance.ToolModel{alliance_id: 1}
        |> Alliance.ToolModel.changeset(%{})
        |> Alliance.ToolModel.validate()

      assert [questionnaire_id: {"can't be blank", _}] = changeset.errors
      refute Alliance.ToolModel.ready?(%Alliance.ToolModel{alliance_id: 1})

      refute Alliance.ToolModel.ready?(%Alliance.ToolModel{
               alliance_id: 1,
               questionnaire_id: "  "
             })

      assert Alliance.ToolModel.ready?(%Alliance.ToolModel{
               alliance_id: 1,
               questionnaire_id: "sel1"
             })
    end

    test "a copy keeps the Alliance and the questionnaire ID" do
      changeset =
        Alliance.ToolModel.changeset(%Alliance.ToolModel{}, :copy, %{
          alliance_id: 1,
          questionnaire_id: "sel1"
        })

      assert %{alliance_id: 1, questionnaire_id: "sel1"} = changeset.changes
    end
  end
end
