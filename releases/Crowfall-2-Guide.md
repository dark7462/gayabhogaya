# Crowfall 2

Native Apple silicon app for macOS 14 and newer. The supplied local build works without OBS for the preview, effects, room scan, menu bar controls and a separate window you can share. It contains a compiled camera extension. A signing identity and Apple provisioning profiles are still needed for activation. The extension has not been tested in a meeting.

## Start

Open Crowfall 2. Click **Start camera**. Allow camera access. Turn off Center Stage, portrait blur, background replacement and Apple Reactions from the macOS video menu.

On first launch, Crowfall 2 tries to copy the two hand poses from the original Crowfall preferences. A check mark and 1H or 2H indicate a saved pose. To record, click **Record Vanish** and hold your pose after the three-second countdown. Do the same for **Record Return** with a different pose. Keep your wrists visible. Click a saved pose to replace it or right-click to forget it. Only normalized joint positions are stored in preferences.

## Scan a moving view

1. Choose a scene with texture near the sides and top of the image. Shelves, door frames and picture edges help. Keep the light steady. Leave the chair where it should appear.
2. Click **Scan room**. The first five seconds are for leaving the frame. The next twelve seconds are for scanning.
3. From behind the camera, turn the laptop slowly in place, first a little left, then right, then back to center. Keep yourself and your hands out of the view. Leave the lid angle unchanged. Keep the same position on the desk. Start with a small arc, about 10 to 15 degrees each way.
4. Check for at least two recorded angles. Once the scan finishes, move back into view. Hold the Vanish pose for about 0.6 seconds or press Space. Stay still until the transition is complete.
5. Once hidden, gently turn the Mac within the scanned range. **Tracking** means the app found a match. **View held** means it kept the previous clean background. Return toward a distinctive scanned angle to recover. Use the Return pose or Space to reappear.

For a fixed camera, **Photo · 5s** takes a single background image as in v1. Both methods store backgrounds only in memory. Stop the camera to clear them. Re-scan after changing lighting, moving furniture or moving the laptop to a new position.

### What moves

The app collects up to 54 clean views with Vision checks for people. The live image guides a search over the views using local gradients and brightness near the sides and top. The closest view is aligned with a small perspective correction for yaw and pitch. The hidden output is made entirely from scanned pixels. People and objects moving in the room after the scan will not update. There is no 3D reconstruction. Large translations, featureless walls, overlapping foreground, moving shadows and fast motion can cause skipped angles, jumps, stretched edges or a hold. The animation uses a snapshot while the flock is flying. Motion tracking resumes in the hidden state.

### Sharing now

Click the overlapping rectangles or choose **Camera output → Open clean video window**. In a meeting, share only **Crowfall Video**. Turn off your regular meeting camera if you want the effect to be the only view of you. Window sharing may include the title bar. Microphone selection is separate. This build does not register a camera device.

Closing the controls leaves the app running. Use the menu bar bird to reopen it, switch visibility, stop the camera, or quit. The camera stays active for sign detection while hidden. Stop sharing before setting up or retaking a scan. This is a visual effect and should not be relied on for privacy.

## Build and verify

The local build needs Apple's Swift and Clang command line tools, the macOS SDK and an Apple silicon Mac. From this source folder run

```sh
./build.sh
./test.sh
```

The ad hoc build is in `build/Crowfall 2.app`. The tests exercise panning, small rotations, temporary loss of texture, an opaque foreground and a light change using original illustrated artwork. To reproduce the optional preview, use a fresh output filename. The encoder needs normal macOS video services.

```sh
swiftc -swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path "$PWD/build/cache" -import-objc-header Bridge.h -O Flight.swift Demo.swift Room.swift Preview/main.swift build/cache/test.o -framework CoreMediaIO -o build/panMovie
build/panMovie "$PWD/build/pan.mp4"
```

## Native virtual camera deployment

The host talks directly to a Core Media I/O sink stream. The bundled system extension publishes a 1280 × 720 BGRA source at 30 fps. It checks the sending client's signing identifier. It supplies dark frames when the host is absent. No OBS or Syphon library is linked.

Use Apple's [camera extension guide](https://developer.apple.com/documentation/coremediaio/creating-a-camera-extension-with-core-media-i-o) and [system extension installation guide](https://developer.apple.com/documentation/systemextensions/installing-system-extensions-and-drivers). The following is a development build path. It still needs verification on a Mac with a configured developer team.

1. In the same Apple Developer team, register a unique host bundle ID and a second ID with the suffix .Camera. Enable System Extension installation for the host and the matching App Group for both. The build script uses TEAMID.hostBundleID.Camera as the app group and Mach service name. Create profiles covering these entitlements and install a matching Mac signing identity with its private key in Keychain.
2. Set TEAM_ID, BUNDLE_ID, SIGN_ID, APP_PROFILE and EXT_PROFILE in your local shell. Use the host bundle ID for BUNDLE_ID, the Keychain signing identity name for SIGN_ID and absolute paths to the two .provisionprofile files. Keep the profiles and keys private. Run `./build.sh "$PWD/signed"`. The script assumes a team ID matching the app ID prefix.
3. Move the signed app to /Applications. Quit the preview build. Open the signed build and choose **Camera output → Install**. Approve in **System Settings → General → Login Items & Extensions → Camera Extensions** if requested. The login launch setting is optional.
4. Start the camera and scan the room. Click **Camera output → Start output**. Choose **Crowfall Camera** in a compatible app. Test the preview before joining a meeting. Stop output before re-scanning. If removing the extension, use **Camera output → Remove** before deleting the signed app.
5. For distribution outside your development environment, use the appropriate Developer ID signing and notarization process. Avoid disabling system security protections.

The supplied build uses a local ad hoc signature. Successful compilation and verification of that signature do not establish system extension activation or compatibility with a particular calling app.
