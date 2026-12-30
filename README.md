# How do you do?

A free, private mood tracker for iPhone and Apple Watch. Drag how you feel into the drop, mix as many moods as you like, and see your month and year in colour.

**[Download it from the App Store](https://apps.apple.com/app/id6852686695)** (iOS 26 or later)

No account, no ads, no tracking. Moods and notes stay on the device.

- [Help and privacy policy](https://sarmaadithya.github.io/how-do-you-do/)
- The app's source code is in [`app`](app)
- `index.html` and `images` are the web page

## Build it yourself

You need a Mac with a version of Xcode that supports iOS 26 and watchOS 26.

1. Open `app/MoodTracker.xcodeproj`.
2. Under **Signing & Capabilities**, choose your own team for each target.
3. Change the bundle identifiers and the app group from `com.adithyasarma.moodtracker` to your own. The app group is also set in `app/Config/AppGroup.entitlements` and `app/Shared/MoodStore.swift`.
4. Run the `MoodTracker` scheme.

The app uses only Apple's frameworks.

## Licence

[MIT](LICENSE)
