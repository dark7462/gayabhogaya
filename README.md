# gayabhogaya

**Crowfall 2.1.1** is a Mac camera effect. Hold one custom hand sign to disappear into a flock of crows and another to return. It works in a local preview or through [LemurCam](https://lemur.cam/) in video calls. No OBS, screen sharing or paid Apple Developer account is required.

[Watch the illustrated gesture test](releases/Crowfall-2.1.1-Gestures.mp4) · [Watch the room tracking demo](releases/Crowfall-2-Pan.mp4)

## Install on another Mac

Use an **Apple silicon Mac** (M-series) with **macOS 14 Sonoma or later** and a camera. This build targets arm64. Clone the repository or copy the project folder to a writable location on the other Mac. If you received a ZIP, extract it first.

### 1. Build and install Crowfall

The included app is locally signed and has not been notarized. Building from source on the destination Mac is the recommended route, especially if macOS blocks a downloaded copy. Leave macOS security protections enabled.

In Terminal, install [Apple’s Command Line Tools](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools) if needed. Skip this step if you already have a working Swift compiler and macOS SDK.

```sh
xcode-select --install
```

Wait for the installer to finish. In Terminal, type `cd ` with a trailing space, drag the extracted project folder into Terminal and press Return. You should be in the folder containing `build.sh`. Run the following commands.

```sh
bash build.sh
codesign --verify --deep --strict --verbose=2 "build/Crowfall 2.1.app"
open build
```

After the build and signature check succeed, drag **Crowfall 2.1.app** from the build folder into **Applications**. Quit a previous version from the bird menu before replacing it. Open the app from Applications. The window title shows **Crowfall 2.1.1**. The shorter filename is intentional.

**Already have a trusted local build?** You can copy `releases/Crowfall 2.1.1.app` to Applications instead if macOS permits it. Install only one copy. If the app will not open, use the source build above.

### 2. Set up the two signs

1. Use **Loop demo** to see the animation before using the camera. Stop the loop, select the physical camera and click **Start camera**. Allow camera access when macOS asks.
2. Click **Record Vanish**. After the three-second countdown, hold your chosen one-hand or two-hand pose with your wrists visible until it saves. Repeat with **Record Return** using a distinct pose. A new Mac needs its own recordings. A check mark means a sign is already saved.
3. Open **Sensitivity** to rehearse without activating the effect. Try both signs, lower your hands and click **Done**. The defaults are **65%** and **0.35 seconds**. Try **80%** for missed signs or **45%** for accidental triggers. If you use two hands and only one is detected, separate them slightly and improve lighting.
4. For a stationary camera, click **Photo · 5s** and step out of view. For gentle camera movement, use [Scan room](#moving-room-view) instead. Return to your seat after capture finishes.
5. Check that **Gestures** is on. Hold Vanish, wait for the transition, then hold Return. Space is a manual fallback when Crowfall has focus. Turn off Center Stage, Reactions and background effects if they interfere.

You can stop here for the local effect. The next steps let other apps use the processed picture.

### 3. Set up LemurCam for calls

1. Download [LemurCam for macOS](https://lemur.cam/) from its official site. This project was tested with version 1.7. Move **LemurCam.app** into **Applications** before opening it.
2. Follow its setup assistant. Under **System Settings → General → Login Items & Extensions**, enable the LemurCam camera extension. It may be grouped by app or under **Camera Extensions**. Follow any restart instructions. Skip the optional microphone setup.
3. In Crowfall, after capturing the room, choose **LemurCam → Start stream**. Use **Copy URL** or copy the address below.
4. In the LemurCam menu bar app open **Settings → Cameras → Add Manually**. Choose **RTSP**, name the source **Crowfall** and enter the following URL. Leave the username and password blank. Save and select Crowfall as the active source.

```text
rtsp://127.0.0.1:18554/crowfall
```

5. In Crowfall’s stream panel click **Check output**. A match confirms that the virtual camera is returning the effect on this Mac. Check your calling app’s preview before joining a call.

Keep both apps running. Use the physical camera in Crowfall, **LemurCam** in your call and your usual microphone for sound. Both apps must run on the same Mac because the stream uses loopback.

### Next time

Open Crowfall, select **Start camera**, capture the empty room again and start the LemurCam stream. The signs, sensitivity settings and LemurCam source persist across sessions. The room scan is cleared when the camera stops.

## Meet and WhatsApp

In [Google Meet](https://meet.google.com/), open **Settings → Video → Camera** and choose **LemurCam**. Allow browser camera access. Check the preview before joining. Turn off Meet background effects. See [Google’s camera settings guide](https://support.google.com/meet/answer/9302964).

In WhatsApp for Mac use the menu bar **Call → Camera → LemurCam**. Selecting the built-in camera here will send the unprocessed picture.

Use your regular microphone for sound. Test an effect before relying on it. Stop the call camera before stopping the Crowfall stream or changing the background.

## Moving room view

1. Use steady light and some visible detail along the sides and top, such as shelves and door frames. Leave the chair where you want it to appear.
2. Stop streaming. Click **Scan room** and leave the frame during the five-second countdown.
3. During the next twelve seconds, turn the laptop slowly in place toward the left, then right, then back to center. Try about 10 to 15 degrees each way. Keep your hands out of view and the lid angle fixed.
4. Check that at least two clean views were recorded. Return to your seat. Start the stream. Vanish and turn gently within the scanned arc.
5. **Tracking** indicates a match. **View held** keeps the last clean view until a clear match returns. Move back toward a scanned angle. Redo the scan if the light, furniture or laptop position changes.

The hidden image uses only the stored views. The camera stays active for tracking and Return detection. Objects that move after the scan will stay in their scanned positions. The room is held still during the crow transition. Significant sideways movement, blank walls and large changes in angle can cause jumps or stretched edges. Stopping the camera clears the room views.

## How recognition was tested

The local test compares the old and new matchers on simulated rotations, wrist shifts and joint jitter using the saved pose coordinates. It also checks wrong hand counts, large rotations, timing and dropped detections. The integration test exercises both transitions on illustrated video. These tests cannot measure live Vision hand detection under your actual lighting and camera angle. Use the practice panel for that check.

## Troubleshooting

| What you see | What to try |
| --- | --- |
| Camera unavailable | Enable the LemurCam extension, follow any restart instructions and reopen your calling app. |
| Ready · waiting for LemurCam | Open a preview or run **Check output**. LemurCam connects on demand. Check that Crowfall is the selected source. |
| No match | Check the preview image and active source. Reload the source once if prompted. Retry with Loop demo. |
| Camera shows the raw video | Select **LemurCam** in the call and the physical camera inside Crowfall. |
| Scan or Photo disabled | Stop streaming and finish any transition or sign recording. |
| Stream failed | Stop any second Crowfall stream or other program using TCP port 18554. |
| Crowfall cannot access the camera | Check **System Settings → Privacy & Security → Camera** for Crowfall 2.1. |

## Privacy

Crowfall keeps the room scan and output check in memory and saves normalized pose coordinates in local preferences. Video is served only while streaming, on IPv4 loopback. Other apps on this Mac can access the unencrypted video without a password while the stream is on. Audio is excluded. Closing the window leaves the menu bar app running. Use **Stop stream**, **Stop camera** or **Quit Crowfall 2.1** when finished. Use the call’s camera-off control for privacy.

## Build and test

The local build targets Apple silicon and macOS 14 or later. Use the Apple Swift and Clang command line tools with the macOS SDK. Run from the extracted source directory.

```sh
./build.sh
./test.sh
./gesture-test.sh
./stream-test.sh
./integration-test.sh
```

The app is in `build/Crowfall 2.1.app`. The first two tests check room tracking and gesture sensitivity. The next two scripts compile standalone test fixtures. Stop any running Crowfall stream before testing. With Python 3 and PyAV installed, run the following commands to start the fixtures and test the video. The integration fixture replays local pose coordinates read-only if available and otherwise uses generated points. Both fixtures use illustrated frames. Neither opens the webcam.

```sh
python3 -m venv build/check
build/check/bin/python -m pip install av
build/check/bin/python StreamTest/check.py build/cache/streamtest
build/check/bin/python IntegrationTest/check.py build/cache/integration build/demo.mp4
```

### Optional LemurCam decoder test

Run `./lemur-test.sh` to fetch the pinned sources for IPCamKit 0.5.0 and the video decoder from LemurCam 1.7, compile a local test client and verify playback and reconnection on the illustrated stream. This developer test requires Git, Python 3 and a network connection to GitHub for the source download. Add a duration argument such as `./lemur-test.sh 95` for a longer run. The app and its regular build have no dependency on these downloads. The test exercises decoding up to the pixel buffer. It cannot activate the extension or test a calling app.

The local app is ad hoc signed. The optional Crowfall-branded extension in the source is a separate development path requiring valid Apple signing profiles. The supplied app uses LemurCam’s signed camera extension.

## Repository layout

- The root contains the current Swift and Objective-C source, app resources and build scripts. The app builds directly from this folder.
- `Artwork/` contains the icon source, image and icon set. `Preview/` contains the room demo renderer.
- `Extension/` contains the optional native camera extension. The standard setup above uses LemurCam.
- `Tests/`, `GestureTests/`, `StreamTest/`, `IntegrationTest/` and `LemurTest/` contain the test fixtures.
- `releases/` contains the versioned apps, source snapshots, guides and demo videos. Use this README for the current installation procedure.
- `build/` is generated locally. It is excluded from Git.
