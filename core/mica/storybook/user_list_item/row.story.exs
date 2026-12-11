defmodule Frameworks.Storybook.Pixel.UserListItem.Row do
  use PhoenixStorybook.Story, :component

  def function, do: &Frameworks.Pixel.UserListItem.row/1

  def variations do
    [
      %Variation{
        id: :default,
        attributes: %{
          item: %{
            photo_url: "/images/profile_photo_default.svg",
            name: "Ada",
            email: "ada@uni.test",
            info: "Invited by Olga Owner, today at 10:00",
            action_buttons: []
          }
        },
        slots: []
      }
    ]
  end
end
