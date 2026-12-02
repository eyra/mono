defmodule Systems.Assignment.GeneralFormTest do
  use Mica.DataCase

  alias Systems.Assignment

  setup do
    %{info: Assignment.Factories.create_info("10", 20)}
  end

  describe "save with paid slots on" do
    test "keeps the participant count from a crafted save event", %{info: info} do
      save(info, %{paid_slots: true, language: true}, %{
        "subject_count" => "50",
        "language" => "nl"
      })

      assert %{subject_count: 20, language: :nl} = Repo.reload!(info)
    end
  end

  describe "save with paid slots off" do
    test "updates the participant count", %{info: info} do
      save(info, %{expected: true}, %{"subject_count" => "50"})

      assert %{subject_count: 50} = Repo.reload!(info)
    end
  end

  defp save(info, content_flags, attrs) do
    socket = %Phoenix.LiveView.Socket{
      assigns: %{
        __changed__: %{},
        id: :general,
        entity: info,
        content_flags: content_flags,
        fabric: Fabric.Factories.create_fabric()
      }
    }

    {:noreply, _socket} =
      Assignment.GeneralForm.handle_event("save", %{"info_model" => attrs}, socket)
  end
end
