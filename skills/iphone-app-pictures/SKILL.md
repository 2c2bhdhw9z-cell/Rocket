---
name: iphone-app-pictures
description: Taking real pictures of an iPhone app's own screens on GitHub's Mac for the owner's Canvas. Use when you build or change an iPhone app (Swift, Expo, React Native, Flutter, Capacitor) or the owner wants to see its screens.
license: MIT
---
# Real pictures of an iPhone app

An iPhone app can't run on this Linux computer, but the owner's GitHub Mac can run it on an iPhone simulator and photograph every screen. It needs no signing and no Apple account. Do it in the same run as the normal build, once a piece of work is finished, not after every small change: Mac minutes are limited.

1. **Give every screen a way in.** In debug builds only, read a launch argument and open that screen straight away, filled with sample data and past any sign-in or welcome screen. Without the argument nothing changes. In Swift:

```swift
#if DEBUG
/// "-rocketScreen league-table" opens that screen for its picture.
let pictureOf = UserDefaults.standard.string(forKey: "rocketScreen")
#endif
```

2. **Photograph them.** Add a job to the repository's Mac workflow, or a workflow of its own. `workflow_dispatch` only works once the file is on the default branch. Keep the steps the normal build needs before `xcodebuild` (XcodeGen, `npm ci`, `pod install`, `flutter pub get`), and use the project's own names for the project or workspace and the scheme.

```yaml
name: App pictures
on: workflow_dispatch
jobs:
  pictures:
    runs-on: macos-26
    timeout-minutes: 40
    steps:
      - uses: actions/checkout@v4
      - name: Build for the simulator
        run: |
          xcodebuild -project App.xcodeproj -scheme App -configuration Debug -sdk iphonesimulator \
            -destination 'generic/platform=iOS Simulator' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
      - name: Photograph every screen
        env:
          SCREENS: "scoreboard add-match league-table"
        run: |
          app=$(find build/Build/Products/Debug-iphonesimulator -maxdepth 1 -name '*.app' | head -1)
          id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
          phone=$(xcrun simctl list devices available | grep -E 'iPhone [0-9]+ Pro \(' | tail -1 | grep -oE '[0-9A-F-]{36}')
          xcrun simctl boot "$phone" || true
          xcrun simctl bootstatus "$phone" -b
          xcrun simctl status_bar "$phone" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3
          xcrun simctl install "$phone" "$app"
          mkdir -p pictures
          # A simulator that just started still shows its own start-up screen for a while.
          xcrun simctl launch "$phone" "$id" && sleep 40
          for s in $SCREENS; do
            xcrun simctl launch --terminate-running-process "$phone" "$id" -rocketScreen "$s"
            sleep 6
            xcrun simctl io "$phone" screenshot --type=png "pictures/$s.png"
          done
      - uses: actions/upload-artifact@v4
        with:
          name: app-pictures
          path: pictures
          retention-days: 3
```

3. **Bring them here.** Start the run, wait for it to finish, download the artifact and unzip it under `/tmp`.
4. **Look at every one** with view_image. A blank page, a permission question or the wrong screen means the way in needs fixing; take it again.
5. **Put them on the Canvas**, one canvas_add each: kind "file", section "screen", the picture's path, and the screen's plain name as title ("League table"). The same title next time replaces the older picture.

If the Mac run can't be made to work, say so plainly and tell the owner they can add their own screenshots on the Canvas with Add. Never put a drawing there instead.
