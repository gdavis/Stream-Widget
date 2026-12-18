# Native window capture test

Open `WindowCapture.xcodeproj` in Xcode, select **My Mac** and run **WindowCapture**. The prototype targets macOS 14 or later. All log entries are simulated. It has no external dependencies or network connections.

## Set up OBS

1. Use a temporary scene. Put a bright **Color Source** underneath the widget. Choose a color that differs from your desktop so you can distinguish transparency from desktop capture.
2. Add **macOS Screen Capture** above it. Set **Method** to **Window Capture** and choose **Stream Widget — Session Log** under **Window**. Leave **Show window shadow** off if offered. Keep the source at its original size for the first pass.
3. Set the pane to 100% opacity, 40 pt corners and no shadow. The color source should show through every corner. Change the source color while the widget stays still. Only transparent areas should change.
4. Record locally. No stream is required. Note the display refresh rate, OBS video FPS, canvas and output sizes, and the widget's target and measured update rate.

## What to check

| Test | Inspect the recording |
| --- | --- |
| Alpha | Sweep opacity through 100%, 50% and 0%. The background should blend with the scene. Text, icons and the ruler should stay visible. Check for a rectangular matte, desktop leakage or dark outlines. |
| Shape | Compare 0, 24 and 40 pt corners on bright and dark sources. Check the antialiased edge. Toggle the app shadow separately from any OBS shadow setting. |
| Motion | Record at least 10 seconds each at 15, 30, 60 and 120 FPS targets. Watch the mint marker and step through consecutive frames to compare the frame numbers. Repeat with simulated events paused to isolate the ruler. |
| Occlusion | With **Always on top** off, cover the widget completely for 10 seconds. Check whether the counter and messages keep updating and the covering window stays out of the capture. Repeat on another Space. |
| Minimize | Use **Minimize** and **Restore**. Note whether capture freezes, disappears or continues, and whether it recovers without intervention. |
| Resize and Retina | Drag an edge to change the dimensions and drag the pane to move it. Compare text at native size and at stream size. If available, move it between displays with different scale factors. |
| Recovery | Close and reopen the widget, then quit and relaunch the app. Check whether OBS finds the same title automatically. Record any need to restart capture or reselect the window. |

The marker crosses the ruler every two seconds. **FRAME** counts updates requested by the app's display link. **updates/s** measures that count over roughly one second. Actual display refresh, SwiftUI rendering and OBS sampling can all differ. The target applies to the ruler and counter. Log transitions run independently.

At 60 app updates/s and 30 recorded frames/s, a typical frame number advances by two. At 15 updates/s and 60 recorded frames/s, each number normally appears about four times. Look for long freezes, irregular jumps or sustained slowdowns relative to the measured rate. Ignore the first second after changing targets.

Use the native approach if the recorded pane preserves alpha, stays legible, and updates smoothly in the intended streaming layout. Document any window states that interrupt capture before deciding whether a browser renderer is needed.
