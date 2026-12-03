defmodule MicaWeb.PlatformTest do
  use ExUnit.Case, async: true

  alias MicaWeb.Platform

  @iphone_safari "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1"
  @ios_app "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 NextApp/1.4.0 iOS"
  @ipad "Mozilla/5.0 (iPad; CPU OS 17_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Mobile/15E148 Safari/604.1"
  @android_chrome "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"
  @android_app "Mozilla/5.0 (Linux; Android 14; Pixel 8; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/131.0.0.0 Mobile Safari/537.36 NextApp/1.0.0 Android"
  @mac_safari "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Safari/605.1.15"
  @windows_chrome "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
  @blackberry "Mozilla/5.0 (BB10; Touch) AppleWebKit/537.1+ (KHTML, like Gecko) Version/10.0.0.1337 Mobile Safari/537.1+"

  describe "classify/1" do
    test "iPhone Safari is ios" do
      assert Platform.classify(@iphone_safari) == :ios
    end

    test "the iOS app's web view is ios" do
      assert Platform.classify(@ios_app) == :ios
    end

    test "an iPad that asks for mobile sites is ios" do
      assert Platform.classify(@ipad) == :ios
    end

    test "Android Chrome and the Android app's web view are android" do
      assert Platform.classify(@android_chrome) == :android
      assert Platform.classify(@android_app) == :android
    end

    test "desktop browsers are desktop" do
      assert Platform.classify(@mac_safari) == :desktop
      assert Platform.classify(@windows_chrome) == :desktop
    end

    test "another mobile system is unknown" do
      assert Platform.classify(@blackberry) == :unknown
    end

    test "a missing user agent is unknown" do
      assert Platform.classify(nil) == :unknown
      assert Platform.classify("") == :unknown
    end
  end
end
