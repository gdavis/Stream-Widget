# Show the Stream Widget overlay in OBS

`stream-widget.lua` is a small script that runs inside OBS and keeps a source pointed at the Stream Widget overlay. OBS identifies a window by an ID that changes every time the app restarts, so without the script you would have to choose the window again after each launch.

Works with OBS 33.0.3 on macOS. It needs no password, plugin or other software.

## Before you start

- OBS needs permission to record the screen. Allow it in **System Settings → Privacy & Security → Screen & System Audio Recording**, then reopen OBS.
- Keep `stream-widget.lua` in a permanent place. OBS loads it from that location every time, so moving or deleting it stops the updates.

## Install the script

1. Open Stream Widget, choose **Show Dashboard** from its menu bar icon and click **Show Widget**.
2. In OBS, choose **Tools → Scripts**.
3. Click **+**, select `stream-widget.lua` and click **Open**.

## Add the overlay to a scene

1. Switch to the scene that should show the overlay.
2. In **Tools → Scripts**, select `stream-widget.lua`.
3. Click **Add Overlay to Scene**. A source named **Stream Widget Overlay** appears and shows the widget within a couple of seconds.
4. Close the Scripts window, then move and resize the source like any other.

To add the overlay to more scenes, switch to each one and click the button again. They all share the same source.

**Using a green screen?** Put the camera source above the overlay in the **Sources** list, with its background keyed out, and move it over the left side of the widget. The backdrop then shows behind you. Choose the backdrop image in Stream Widget's settings.

**Already have a source for the widget?** Choose it under **Overlay source** instead of clicking the button, and it keeps its size and position. The list shows only **macOS Screen Capture** sources with **Method** set to **Window Capture**.

OBS saves scripts with each scene collection. Repeat both sections in any other collection that shows the overlay.

## Everyday use

Open OBS and Stream Widget in either order, then show the widget. **Start Session** shows it too. The source updates by itself.

- Scrolling the widget shows on stream, including the **Jump to Latest** button.
- The Dashboard and other Stream Widget windows are never captured by this source.
- The widget keeps its proportions when you resize it. If its size changes, check that the source still fits the scene.
- While the widget is hidden or the app is closed, OBS may keep showing the last image. Hide the source in OBS to remove it.

## Update the script

Replace the file in the same place, then select it in **Tools → Scripts** and click the reload button.

## If the overlay doesn't appear

1. Hide the widget and show it again. The script stops looking after 10 tries and starts over each time the widget is shown.
2. Check that the right source is selected under **Overlay source**.
3. Click **Script Log** in the Scripts window. `Capturing overlay window` means the script found the widget. `Couldn't find the overlay window` means OBS can't see it, so check the recording permission above.

## How it works

Each time the widget is shown, Stream Widget writes its window ID to `~/Library/Application Support/Stream Widget/overlay-window`. The script checks that file once a second. When it changes, the script switches the source to that window, but only if the window is named **Overlay** and belongs to Stream Widget.
