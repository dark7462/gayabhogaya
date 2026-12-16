# Crowfall 2.1 for Mac

Turn a saved hand sign into a flock of crows and use a different sign to come back. Crowfall runs the effect on this Mac. [LemurCam](https://lemur.cam/) supplies the virtual camera, so compatible calling apps list it as **LemurCam**. No OBS, screen sharing or Apple Developer membership is needed for this route.

## First run on this Mac

1. Open **Crowfall 2.1** in Applications. The older Crowfall builds have separate controls. Stop their camera if it is still running.
2. Click **LemurCam** at the top. If **Reload source** appears, click it once. The Crowfall profile was saved while LemurCam was running. Reloading restarts LemurCam to read it. Do this before joining a call.
3. Click **Open Extensions**. In **System Settings → General → Login Items & Extensions**, enable LemurCam under **Camera Extensions**. In the by-app layout look under **LemurCam**. Confirm the macOS prompt locally. Follow any restart prompt from LemurCam. The microphone add-on is optional and unused here.
4. Check the result in Crowfall. The panel should show **Camera available**. If the source is missing, use the LemurCam menu bar icon → **Settings → Cameras → Add Manually**. Choose RTSP, name it **Crowfall** and enter `rtsp://127.0.0.1:18554/crowfall` with no username or password. Select Crowfall as the active camera.
5. To test the effect without showing your room, choose **Loop demo**, then **LemurCam → Start stream → Check output**. When prompted, allow Crowfall camera access. This check reads only the LemurCam device and compares its image with recent Crowfall frames. A match confirms the local return path. It cannot verify what a remote participant sees. Stop the demo stream before switching to real video.

## Use your hand signs

- Select the built-in camera in Crowfall and click **Start camera**. Disable Center Stage, portrait blur, background replacement and Apple Reactions for steadier alignment and fewer accidental overlays.
- A check mark next to **Vanish** and **Return** means those poses were imported. **2H** means a two-hand pose. To replace one, click its button and hold a distinct one-hand or two-hand pose after the three-second countdown. Keep your wrists in view. Right-click a pose to forget it.
- For a fixed camera click **Photo · 5s** and step out. To move the camera, use **Scan room** as described below.
- Hold your Vanish sign for about 0.6 seconds and keep still through the transition. Use the Return sign to reappear. Space works when Crowfall has focus. The menu bar bird also lets you trigger the effect and stop the stream while the window is closed.
- Click **LemurCam → Start stream** again after changing from the demo to the camera. Check output before a call. Leave both apps running.

## Meet and WhatsApp

In [Google Meet](https://meet.google.com/), open **Settings → Video → Camera** and choose **LemurCam**. Allow browser camera access. Check the preview before joining. Turn off Meet background effects. See [Google’s camera settings guide](https://support.google.com/meet/answer/9302964).

In WhatsApp for Mac, use the camera picker in the video call controls if available. Choose **LemurCam** if it appears. The installed version did not expose a standalone camera preview in the settings checked. Compatibility with WhatsApp still needs confirmation. Selecting the physical camera will send the unprocessed picture.

Use your regular microphone for sound. Test an effect before relying on it. Stop the call camera before stopping the Crowfall stream or changing the background.

## Moving room view

1. Use steady light and some visible detail along the sides and top, such as shelves and door frames. Leave the chair where you want it to appear.
2. Stop streaming. Click **Scan room** and leave the frame during the five-second countdown.
3. During the next twelve seconds, turn the laptop slowly in place toward the left, then right, then back to center. Try about 10 to 15 degrees each way. Keep your hands out of view and the lid angle fixed.
4. Check that at least two clean views were recorded. Return to your seat. Start the stream. Vanish and turn gently within the scanned arc.
5. **Tracking** indicates a match. **View held** keeps the last clean view until a clear match returns. Move back toward a scanned angle. Redo the scan if the light, furniture or laptop position changes.

The hidden image uses only the stored views. The camera stays active for tracking and Return detection. Objects that move after the scan will stay in their scanned positions. The room is held still during the crow transition. Significant sideways movement, blank walls and large changes in angle can cause jumps or stretched edges. Stopping the camera clears the room views.

## Verification on this Mac

| Test | Result |
| --- | --- |
| Custom gestures | The two saved two-hand templates triggered the correct transitions on the illustrated fixture. Synthetic single-hand, two-hand, hand-order and distractor tests passed. |
| Room tracking | All 83 simulated pans and 57 rotations matched. Real room performance depends on the scan and lighting. |
| Video transport | The LemurCam 1.7 video decoder and IPCamKit 0.5.0 decoded 2,851 frames at 1280 × 720 over 95 seconds with no reported lost packets. A second viewer connected and reconnected during the run. |
| Installed camera | macOS reported that LemurCam was waiting for user activation. The in-app return check requires the extension. |
| Calling apps | Meet displayed a camera permission requirement. WhatsApp did not expose a standalone camera preview. No call was placed and neither app’s live output was verified. |

The accompanying stream test video uses original illustrated artwork. It has no webcam recording or sound.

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
./stream-test.sh
./integration-test.sh
```

The app is in `build/Crowfall 2.1.app`. The first test runs the synthetic room tracker. The next two scripts compile standalone test fixtures. Stop any running Crowfall stream before testing. With Python 3 and PyAV installed, run the following commands to start the fixtures and test the video. The integration fixture replays local pose coordinates read-only if available and otherwise uses generated points. Both fixtures use illustrated frames. Neither opens the webcam.

```sh
python3 -m venv build/check
build/check/bin/python -m pip install av
build/check/bin/python StreamTest/check.py build/cache/streamtest
build/check/bin/python IntegrationTest/check.py build/cache/integration build/demo.mp4
```

### Optional LemurCam decoder test

Run `./lemur-test.sh` to fetch the pinned sources for IPCamKit 0.5.0 and the video decoder from LemurCam 1.7, compile a local test client and verify playback and reconnection on the illustrated stream. This developer test requires Git, Python 3 and a network connection to GitHub for the source download. Add a duration argument such as `./lemur-test.sh 95` for a longer run. The app and its regular build have no dependency on these downloads. The test exercises decoding up to the pixel buffer. It cannot activate the extension or test a calling app.

The local app is ad hoc signed. The optional Crowfall-branded extension in the source is a separate development path requiring valid Apple signing profiles. The supplied app uses LemurCam’s signed camera extension.
