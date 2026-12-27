cask "logijuice" do
  version "0.1.3"
  sha256 "666233f81977b9867f0f3d5c5b001dfdfb5876de5f93b41f9863d5fc2992953b"

  url "https://github.com/Land-o-Clusters/logijuice/releases/download/v#{version}/LogiJuice-#{version}.zip"
  name "LogiJuice"
  desc "Unofficial battery levels and alerts for Logi Bolt receiver devices"
  homepage "https://github.com/Land-o-Clusters/logijuice"

  depends_on macos: :sonoma

  app "LogiJuice.app"
  binary "#{appdir}/LogiJuice.app/Contents/Resources/bin/logijuice"

  uninstall quit: "com.penguinspecz.logijuice"

  zap trash: [
    "~/Library/Application Support/logijuice",
    "~/Library/Group Containers/group.com.penguinspecz.logijuice",
    "~/Library/Preferences/com.penguinspecz.logijuice.plist",
  ]
end
