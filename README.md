# speakerr

A free, open-source macOS system-wide 10-band parametric equalizer with native two-speaker playback, microphone calibration, and synchronization.

speakerr sits in your menu bar and applies real-time EQ processing to all system audio, letting you fine-tune your listening experience across any app.

## Screenshots

Tray Menu:
<br />
<img src="docs/Screenshot%202026-04-17%20at%2020.26.21.png" alt="speakerr screenshot 1" width="500" />

Main Menu:
<br />
<img src="docs/Screenshot%202026-04-17%20at%2020.26.42.png" alt="speakerr screenshot 2" width="500" />

## Features

- **10-Band Parametric EQ (Expandable)** - Starts at 10 bands (32Hz to 16kHz) and supports adding/removing bands in Advanced Options
- **7 Filter Types Per Band** - Peak, Low Shelf, High Shelf, Low Pass, High Pass, Notch, and Band Pass
- **±12dB Slider Range** - Fast musical shaping with real-time visual feedback
- **Real-time Response + Spectrum Views** - See both the computed EQ response and live post-EQ spectrum activity
- **Dual Bypass Controls** - Separate "Audio" (full processing) and "EQ" (filters only) toggles for fast A/B checks
- **Built-in Presets** - Flat, Bass Boost, Treble Boost, Vocal, Rock, Electronic, Acoustic
- **Custom Presets** - Save and load your own EQ configurations
- **A/B Compare Snapshots** - Save two temporary EQ states and switch between them instantly
- **Per-Device Profiles** - Save EQ per output device, auto-restore on switch, and auto-save ongoing tweaks (with auto-save toggle)
- **Proper Gain Staging** - Separate headroom (-12 to 0 dB) and post-EQ volume (-40 to +40 dB)
- **Limiter / Clip Guard** - Final output safety stage with configurable ceiling (default: -1 dBFS)
- **Auto-Stop EQ Clipping** - Optional safeguard that automatically trims headroom if the EQ stage clips
- **Output Safety Status** - Separate EQ-stage clipping and post-EQ output status (limited/clipping)
- **Peak-Hold Safety Meters** - Live EQ/output dBFS with held peaks and one-click meter reset
- **HDMI Volume Control** - Software volume slider for HDMI outputs (macOS disables hardware control)
- **Global Output Switch Shortcut** - Press Control+Option+Command+O to cycle to the next output device instantly
- **Shortcut Target Selection** - Choose exactly which output devices are included in shortcut cycling
- **AutoEQ Integration** - Search and apply headphone correction curves from [AutoEQ](https://github.com/jaakkopasanen/AutoEq), including manual catalog refresh
- **AutoEQ Quick Filters** - Narrow catalog by headphone type and favorites for faster selection
- **AutoEQ Favorites Priority** - Optionally keep starred headphones pinned at the top of results
- **AutoEQ Text Import** - Import AutoEQ `ParametricEQ.txt` or `GraphicEQ.txt` files directly
- **Quick Help Popover** - Built-in in-app guidance for setup and controls
- **Menu Bar App** - Always accessible, no dock icon clutter
- **Launch at Login** - Optional auto-start with your Mac
- **Sample Rate Handling** - Attempts automatic sample-rate matching across input/output devices
- **Configurable Latency & Buffer Controls** - Tune I/O buffer size, ring buffer capacity, and target queue depth to balance latency vs stability on your system
- **Undo / Redo** - Full undo/redo history for EQ band changes (Cmd+Z / Cmd+Shift+Z)
- **Settings Export / Import** - Back up and restore all app settings, custom presets, and device profiles as a JSON file
- **Two-Speaker Playback** - Run a synchronized stereo pair through one native CoreAudio session
- **Speaker Routing Modes** - Use stereo-preserving or mono-broadcast routing with independent per-speaker EQ and volume
- **Microphone Calibration** - Measure acoustic arrival times from the listening position and apply fractional-delay compensation
- **Calibration Recheck** - Recheck alignment without stopping the audio session, with explicit correction when needed
- **Lifecycle Recovery** - Detect speaker disconnects, reconnects, sample-rate changes, and wake events; rebuild the route and mark calibration stale
- **Native Menu-Bar Controller** - Select speakers and inputs, start/stop playback, calibrate, recheck, and inspect timing diagnostics

## Requirements

- macOS 15.0 or later on Apple Silicon
- Xcode 16 or later
- [BlackHole 2ch](https://github.com/ExistentialAudio/BlackHole) virtual audio driver for the existing system-wide EQ path

## Two-speaker playback and synchronization

Speakerr supports a synchronized pair of physical output devices. The menu-bar app selects exactly two speakers, creates a private CoreAudio aggregate, enables drift compensation for the secondary device, and keeps one persistent output session for programme audio and calibration. Each speaker has its own fractional delay, EQ chain, volume, and channel mapping.

The app can:

- route BlackHole system audio to both selected speakers;
- preserve stereo or broadcast mono to both outputs;
- calibrate arrival-time differences from the laptop microphone;
- recover from speaker reconnects and sleep/wake events by rebuilding the route;
- retain delay values while correctly marking calibration stale until it is rechecked; and
- restore the previous macOS output route when playback stops.

> **Listening position:** speakerr assumes you are standing or sitting at the position of your laptop. Keep the laptop at your listening position during calibration and playback; the sync is intended to sound correct from there.

The CLI diagnostics remain available for device discovery, manual playback, calibration, and system-audio testing. The direct calibration/playback commands do not require CamillaDSP; programme audio requires BlackHole (or another stereo virtual/loopback input).

```bash
xcodegen generate
xcodebuild -project speakerr.xcodeproj -scheme speakerr-test -configuration Debug -derivedDataPath /tmp/speakerr-build build
/tmp/speakerr-build/Build/Products/Debug/speakerr-test devices
/tmp/speakerr-build/Build/Products/Debug/speakerr-test play
```

See [two-speaker playback](docs/PHASE_0_1.md) for routing architecture, controls, constraints, tests, and the reproduction procedure.

See [microphone calibration](docs/PHASE_2_5.md) for the host-time timing model, estimator limits, CLI options, and measured Bose/MIDDLETON results. See [device lifecycle and system-audio playback](docs/PHASE_6_8A.md) and the [native UI architecture](docs/UI_PHASE.md) for the integrated application behavior.

## Installation

### Step 1: Install BlackHole

BlackHole is a free virtual audio driver that routes system audio through speakerr.

```bash
brew install blackhole-2ch
```

Or download directly from [BlackHole Releases](https://github.com/ExistentialAudio/BlackHole/releases).

### Step 2: Install speakerr

Visit the website for screenshots and a quick feature overview:

- [https://brimell.github.io/speakerr/](https://brimell.github.io/speakerr/)

**Option A: Download Release (Recommended)**

1. Download the latest DMG from [Releases](https://github.com/brimell/speakerr/releases)
2. Open the DMG and drag speakerr to Applications
3. If macOS blocks the app: Right-click → Open → Open

**Option B: Build from Source**

```bash
# Install Xcode Command Line Tools
xcode-select --install

# Install XcodeGen
brew install xcodegen

# Clone and build
git clone https://github.com/brimell/speakerr.git
cd speakerr
xcodegen generate
xcodebuild -project speakerr.xcodeproj -scheme speakerr -configuration Release build
```

## Setup Guide

### Initial Configuration

1. **Set BlackHole as System Output**
   - Open **System Settings → Sound → Output**
   - Select **BlackHole 2ch**
   - This routes all system audio through BlackHole

2. **Launch speakerr**
   - Open from Applications or Spotlight
   - Look for the slider icon (☰) in the menu bar
   - Grant microphone access when prompted (required to capture audio from BlackHole)

3. **Configure Audio Routing**
   - **Input**: Should auto-select "BlackHole 2ch"
   - **Output**: Select your actual speakers or headphones (e.g., MacBook Speakers, AirPods, Scarlett 2i2)

4. **Start Processing**
   - Click the **Start** button
   - Status indicator turns green when running

### Audio Signal Flow

```
┌─────────────┐    ┌───────────┐    ┌──────────────────────────────────────┐    ┌─────────────┐
│  Your Apps  │ →  │ BlackHole │ →  │               speakerr              │ →  │  Speakers   │
│ (Spotify,   │    │   (2ch)   │    │ Headroom → EQ → Volume → Limiter    │    │ (Real Audio │
│  YouTube)   │    │           │    │                                      │    │   Output)   │
└─────────────┘    └───────────┘    └──────────────────────────────────────┘    └─────────────┘
```

## Usage

### EQ Controls

| Action | Effect |
|--------|--------|
| Drag slider **up** | Boost frequency (orange, up to +12dB) |
| Drag slider **down** | Cut frequency (blue, down to -12dB) |
| Center position | No change (0dB) |
| Toggle switch | Enable/disable EQ processing |

### Audio vs EQ Toggles

- **Audio toggle**: Enables or bypasses the entire chain (headroom + EQ + output stages)
- **EQ toggle**: Bypasses only EQ filters while keeping the rest of the chain active

This makes it easier to run quick A/B checks without losing gain staging.

### Real-time Visual Monitoring

- **Response graph**: Shows the computed frequency response of your active band/filter setup
- **Spectrum analyzer**: Shows live post-EQ spectrum activity in real time

Use both together to correlate what you hear with what the processing is doing.

### Advanced Parametric Controls

Each band includes additional controls under the slider:

- **Filter type menu**: Peak, LS, HS, LP, HP, Notch, BP
- **Frequency field**: Set exact center/cutoff frequency (20Hz to 20kHz)
- **Q field**: Set bandwidth/resonance for precise shaping
- **Band add/remove controls**: Add a new band, remove the last band, or remove an individual band

### Presets

- **Select Preset**: Use the dropdown menu to choose built-in or custom presets
- **Save Custom**: Click **+** to save current EQ settings
- **Delete Custom**: Click trash icon (only available for custom presets)
- **Reset**: Click Reset button to return all bands to 0dB

### Launch at Login

Check the "Launch at Login" box to have speakerr start automatically when you log in. This setting is managed through macOS Login Items.

### Per-Device Profiles

speakerr automatically remembers your EQ settings for each output device:

1. **First time with a device**: Adjust your EQ settings and click "Save Profile"
2. **Returning to a device**: Your saved EQ enabled state, bands, and volume are automatically restored
3. **After saving once**: Further changes are auto-saved to that device profile
4. **HDMI displays**: A software volume slider appears since macOS disables hardware volume control for HDMI

This is perfect for users who switch between headphones, speakers, and HDMI displays with different audio characteristics.

You can delete a saved device profile at any time from the profile controls row.

### Quick Output Device Shortcut

Use the global shortcut **Control+Option+Command+O** to jump to the next available output device without opening the app UI.

- By default, it cycles through all outputs
- In the **Targets** menu, you can limit cycling to specific outputs (for example: speakers + headphones only)
- Shortcut switches also update your saved output device selection

### Latency & Buffer Controls

speakerr uses a three-stage buffering pipeline to balance latency and stability. All controls are in **Advanced Options → Latency**.

| Control | Range | Effect |
| ------- | ----- | ------ |
| **I/O Buffer** | 64–4096 frames | How often audio is processed per callback. Lower = less latency, higher CPU pressure. |
| **Ring Capacity** | 1×–16× | Internal buffer space (multiple of I/O buffer). Higher = more stable, more latency tolerance. |
| **Target Queue** | 1×–ring capacity | Keeps the ring buffer near this depth, trimming older frames to prevent A/V drift. |

The **Effective** readout shows the actual frame sizes negotiated with your audio hardware (devices may clamp to supported values).

**Recommended starting points:**

| Profile | I/O Buffer | Ring Capacity | Target Queue |
| ------- | ---------- | ------------- | ------------ |
| Balanced (default) | 256 | 4× | 2× |
| Low Latency | 64–128 | 2–4× | 1–2× |
| Maximum Stability | 512–1024 | 6–8× | 3–4× |

- **Hearing crackles / pops** → increase I/O buffer or ring capacity
- **Audio feels delayed** → decrease I/O buffer or target queue
- **Audio drifts out of sync** → lower target queue
- **Unstable when switching devices** → increase ring capacity
- HDMI and Bluetooth outputs typically need higher buffer sizes

Changing these settings briefly restarts the audio engine.

### Import AutoEQ Text Files

In addition to browsing AutoEQ inside the app, you can import downloaded AutoEQ text files:

1. Click the **import icon** next to the preset and AutoEQ buttons
2. Select an AutoEQ `ParametricEQ.txt` file (or `GraphicEQ.txt`)
3. speakerr parses and applies the curve to your current EQ

This is useful when sharing tuned files or testing custom AutoEQ exports.

### AutoEQ Headphone Correction

speakerr integrates with the [AutoEQ](https://github.com/jaakkopasanen/AutoEq) project to provide scientifically-measured frequency response corrections for popular headphones.

1. Click the **headphones icon** (🎧) next to the preset menu
2. Search for your headphones or browse the list
3. Click to apply the correction curve
4. Your EQ is automatically adjusted to flatten your headphone's frequency response

**Included headphones (150+):**
- Over-ear: Sennheiser HD 560S/600/650/800, Beyerdynamic DT 770/880/990, Sony WH-1000XM4/XM5, Audio-Technica ATH-M50x, HiFiMAN Sundara/Ananda/Edition XS, Focal Utopia/Clear, AKG, Meze, Audeze
- In-ear: Apple AirPods Pro/Pro 2, Sony WF-1000XM4/XM5, Samsung Galaxy Buds, Shure SE series, Moondrop (Aria/Chu/Kato/KXXS), Etymotic ER2/ER4, 7Hz, Tin HiFi, KZ, Truthear, FiiO
- Gaming: HyperX Cloud II, SteelSeries Arctis, Razer BlackShark, Logitech G Pro
- On-ear: Koss Porta Pro/KPH40, Grado SR series

The correction curves are fetched from the AutoEQ database and converted to our 10-band format.

## Troubleshooting

### No Audio Output

1. Verify BlackHole is set as system output in System Settings → Sound
2. Check speakerr shows "Running" status (green indicator)
3. Ensure the correct output device is selected in speakerr
4. Try clicking Stop, then Start again

### No Sound from Specific Apps

Some apps have their own audio output settings. Check the app's preferences and ensure it's using "System Default" or "BlackHole 2ch" as output.

### "Microphone Access" Prompt

speakerr requires microphone permission to capture audio from BlackHole. This is a macOS security requirement for any app that reads audio input.

- Click **Allow** when prompted
- If previously denied: System Settings → Privacy & Security → Microphone → Enable speakerr

### App Won't Open (Blocked by macOS)

For unsigned builds, macOS Gatekeeper may block the app:

1. Right-click the app → **Open** → **Open**
2. Or: System Settings → Privacy & Security → Click **Open Anyway**

### Audio Crackling or Dropouts

- Close other audio-intensive applications
- Try a different output device
- Check Audio MIDI Setup to ensure sample rates match (44.1kHz or 48kHz)

### Sample Rate Mismatch Errors

speakerr attempts to match sample rates automatically. If issues persist:

1. Open **Audio MIDI Setup** (in /Applications/Utilities)
2. Set both BlackHole and your output device to the same sample rate
3. Restart speakerr

## Project Structure

```
speakerr/
├── speakerr/
│   ├── SpeakerrApp.swift           # App entry, menu bar setup
│   ├── ContentView.swift            # Main UI
│   ├── Audio/
│   │   ├── AudioEngine.swift        # Core Audio routing (AUHAL)
│   │   └── BiquadFilter.swift       # Parametric EQ DSP
│   ├── Models/
│   │   ├── EQModel.swift            # EQ state management
│   │   ├── EQPreset.swift           # Preset definitions
│   │   ├── AudioDeviceManager.swift # Device enumeration
│   │   ├── AutoEQManager.swift      # AutoEQ catalog/search/fetch
│   │   ├── DeviceProfile.swift      # Per-device profile persistence
│   │   └── LaunchAtLogin.swift      # Login item management
│   └── Views/
│       ├── EQSliderView.swift       # Custom EQ slider
│       └── AutoEQView.swift         # AutoEQ search/apply UI
├── scripts/
│   └── build-release.sh             # DMG build script
├── project.yml                      # XcodeGen configuration
└── README.md
```

## Technical Details

- **Audio Framework**: Core Audio with AudioToolbox AUHAL units
- **DSP**: Biquad filters implementing peak, shelf, pass, notch, and band-pass EQ (Audio EQ Cookbook)
- **UI**: SwiftUI with MenuBarExtra
- **Audio Format**: 32-bit float, non-interleaved stereo
- **Latency**: Minimal (256-512 sample buffer)

## Building a Release

```bash
./scripts/build-release.sh
```

This creates a DMG installer in the `build/` directory.

## Publishing to GitHub Releases

Use the publish script to build and upload the latest DMG to GitHub Releases.

Prerequisites:

```bash
brew install gh
```

### Configure with `.env` (Recommended)

Copy the example file and fill in your values:

```bash
cp .env.example .env
```

Common fields:

- `GITHUB_REPOSITORY` (for example `brimell/speakerr`)
- `GH_TOKEN` or `GITHUB_TOKEN` (optional if `gh auth login` is already set up)
- `RELEASE_TAG`, `RELEASE_TITLE`, `RELEASE_NOTES`
- `RELEASE_SKIP_BUILD=true` if you want upload-only by default

Then run:

```bash
./scripts/publish-release.sh
```

Optional: use a different env file:

```bash
./scripts/publish-release.sh --env-file .env.release
```

### CLI + Auth Notes

You can authenticate either by:

- Running `gh auth login`, or
- Providing `GH_TOKEN` / `GITHUB_TOKEN` in your `.env`

Default usage (build + upload):

```bash
./scripts/publish-release.sh
```

Useful options:

```bash
# Upload an already-built DMG
./scripts/publish-release.sh --skip-build

# Override release metadata
./scripts/publish-release.sh --tag v1.0.1 --title "speakerr v1.0.1" --notes "Release notes here"

# Publish to a specific repository
./scripts/publish-release.sh --repo brimell/speakerr
```

Behavior:

- Uses `v<CFBundleShortVersionString>` as the default tag
- Creates the release if it does not exist
- Uploads/replaces the DMG asset if the release already exists

For signed distribution:
```bash
# Sign the app
codesign --deep --force --verify --verbose --sign "Developer ID Application: Your Name" build/DerivedData/Build/Products/Release/speakerr.app

# Notarize
xcrun notarytool submit build/speakerr-Installer.dmg --apple-id your@email.com --team-id TEAMID --password app-specific-password
```

## License

MIT License - See [LICENSE](LICENSE) file for details.

## Acknowledgments

- [BlackHole](https://github.com/ExistentialAudio/BlackHole) by Existential Audio - Virtual audio driver
- [Audio EQ Cookbook](https://www.w3.org/2011/audio/audio-eq-cookbook.html) by Robert Bristow-Johnson - Biquad filter coefficients
- Built with SwiftUI and Core Audio

## Native vintage audio

Choose **Vintage** in the preset menu: 1900s Wax Cylinder, 1920s Acoustic Gramophone, 1930s Shellac Record, 1940s AM Radio, 1950s Jukebox, 1970s Vinyl or 1980s Cassette. The gramophone combines mono 300–3500 Hz bandwidth, resonant horn coloration, worn shellac texture, pitch instability and distortion for a pronounced transformation.

The vintage panel provides bypass, intensity, condition (Mint/Played/Worn/Thrashed), noise, crackle, wow, distortion and width. Expand **Advanced Vintage Effects** for individual tone shelves, horn and room coloration, pitch variation, exact RPM, noise and transient levels, compression, and silence timing. Sliders include editable numeric fields for precise adjustments across the engine’s full supported ranges; intensity runs from 0–200%. Percentage fields use 0–1 for 0–100%. Reset to preset defaults at any time. Save customized effects through the existing custom preset control. Wow is slow pitch wander; flutter is faster variation; surface noise is continuous texture; crackle consists of shaped transient events; saturation adds nonlinear harmonics.

Spotify, Apple Music, YouTube and other apps use the existing BlackHole route without service integration. Vintage coloration is separate from EQ/AutoEQ correction: EQ bypass retains vintage sound, while Audio bypass disables both. Conventional presets and Reset disable vintage processing. Vintage state is included in saved settings and device profiles; older JSON defaults to disabled.

Two-speaker effects run once on shared programme audio; per-speaker correction and calibration retain their own paths. Pitch processing adds parameter-dependent delay (approximately 2.2 ms nominal for the gramophone, plus filter delay); calibration probes bypass it. These are creative historical models, not measured hardware reproductions. If wear is excessive, lower noise, condition or intensity; for dropouts, increase the existing buffer controls. Listening validation and hardware rechecks remain outstanding. See [technical details and verification limits](docs/VINTAGE_DSP.md).

Development offline example (preset indexes follow the order above):

```bash
speakerr-test vintage-render 1 input.wav gramophone.wav
speakerr-test vintage-render 1 sweep gramophone-sweep.wav
```
