# Nightwatch · Interactive Batman Wallpaper

A native macOS menu-bar app that makes a pair of illustrated eyes follow the pointer. The original setup used a Batman illustration. This repository ships a small robot demo drawn at build time. Bring your own artwork for a custom desktop.

## Try the demo

Tested on macOS Tahoe 26.2 with Apple silicon, Swift 6.2 and Python 3.9. The login control uses macOS 13+ APIs. Earlier systems and Intel Macs are untested. Install the Xcode Command Line Tools and use Python 3.9–3.12.

```sh
git clone https://github.com/sanchit2905/Interactive-Batman-Wallpaper.git
cd Interactive-Batman-Wallpaper
python3 -m venv .venv
source .venv/bin/activate
python3 -m pip install -r requirements.txt
bash build.sh
open build/Nightwatch.app
```

The build runs nine gaze checks before you launch. Reveal the desktop and move the pointer from the upper left to the lower right. Both white lights on the turquoise robot should follow together. Hold still for 2.5 seconds to see them ease back to center.

For daily use, quit the demo and drag the built app into your Applications folder. Open that copy and use the eye menu to enable tracking, adjust sensitivity and animation speed, or enable launch at login. Only run one copy at a time.

## How it works

AppKit places a click-through window behind the icons on the primary display across Spaces. The image fills the screen with centered cropping. Two Core Animation layers share the same scale and a bounded, interpolated offset. The app reads pointer coordinates locally. It leaves system wallpaper and lock-screen settings alone.

## Configure your own wallpaper

Choose an opaque image with two bright white eyes surrounded by solid black. Use an image editor to read pixel coordinates from the top left of the upright image. Save a JSON file like this example for the 1600 × 1000 demo.

```json
{
  "eyes": [
    [[650,440],[730,440],[730,520],[650,520]],
    [[870,440],[950,440],[950,520],[870,520]]
  ],
  "box": [630,420,970,540],
  "travel": [42,26]
}
```

- **eyes** holds two non-overlapping polygons. Trace around each eye including its antialiased edge. The builder turns brightness into opacity and fills each original polygon with black. Avoid brows and background details.
- **box** is the shared crop in left, top, right, bottom order. Include both polygons with margin. Its center is the gaze origin.
- **travel** limits horizontal and vertical movement in source pixels. Start small and keep the whole eye inside the black area at every extreme.

Quit Nightwatch, activate the virtual environment and rebuild from the repository root.

```sh
bash build.sh ../portrait.png ../geometry.json
open build/Nightwatch.app
```

Keep your originals outside the repository. The generated app embeds the image. Share a custom build only if you have redistribution rights. Rebuild without arguments to restore the robot.

## Performance and troubleshooting

- The timer targets 60 updates per second during motion and checks the pointer every 80 ms when settled. It pauses on lock, sleep and reported full window occlusion. Actual energy use depends on visibility and display settings. Check Activity Monitor on your Mac.
- **Eyes stay still** — Reveal the primary desktop, check Eye Tracking and move the pointer. Quit any competing desktop overlay.
- **Dark patches or double edges** — Use a pure black eye surround, include the entire bright edge and reduce travel. Textured faces need a different background restoration method.
- **Login needs approval** — Open System Settings → General → Login Items & Extensions and check the installed copy.
- **Build fails** — Check that the virtual environment is active and that Swift and the macOS SDK are installed. Python, NumPy and Pillow are build dependencies only.

## Remove

Disable Launch at Login, choose Quit Nightwatch and move the app to Trash. The underlying desktop becomes visible immediately. The build directory and virtual environment can also be discarded.

## License

[MIT](LICENSE) covers the original code and procedural demo. No Batman artwork, videos or rights to third-party characters are included. This is an independent project.

## Hover outline

Move the pointer onto the demo robot’s mouth. A white line traces its perimeter in 1.6 seconds, stays lit while hovered and fades over 0.3 seconds on exit. An exterior mask keeps the symbol interior intact. Hover works independently of Eye Tracking and shares the existing pointer timer.

For your own artwork add an optional top-level entry to the geometry JSON, for example `"hover": {"box": [730, 640, 870, 690], "threshold": 100}`. Use a tight crop around one dark silhouette on a lighter background, with a few pixels of clear margin on every side. Choose a grayscale threshold between the two tones (0–254). The builder interpolates edge crossings, selects the longest closed contour and embeds it in the app. No image scanning runs on the desktop. Omit the entry for eyes only.
