defmodule Systems.Account.UserTest do
  use ExUnit.Case, async: true

  alias Systems.Account

  describe "label/1" do
    test "trims spaces around the display name" do
      user = %Account.User{email: "ada@uni.test", displayname: "  Ada  ", profile: nil}

      assert Account.User.label(user) == "Ada"
    end

    test "uses the display name when the full name is only spaces" do
      user = %Account.User{
        email: "ada@uni.test",
        displayname: "Ada",
        profile: %Account.UserProfileModel{fullname: "   "}
      }

      assert Account.User.label(user) == "Ada"
    end

    test "uses the email's local part when the display name is only spaces" do
      user = %Account.User{email: "ada@uni.test", displayname: "   ", profile: nil}

      assert Account.User.label(user) == "ada"
    end
  end
end
