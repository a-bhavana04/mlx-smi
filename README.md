## MLX-SMI (macOS)

MLX-SMI is a **macOS menu bar utility** that monitors local system + ML inference–relevant telemetry **safely**, with a conservative sampling rate and graceful degradation when metrics are unavailable.

![MLX-SMI menu bar demo](demo.png)
## Features

- **Memory (Unified Memory + pressure proxy)**
  - Active / inactive / **wired** / free breakdown (public APIs)
  - “Wired memory” is shown prominently as a **GPU-locked / wired-like proxy**
  - Best-effort **pressure proxy** derived from vm stats
  - (Optional) a **process memory pressure** signal may be added later; UI will show “Unavailable” if not present
- **Top processes**
  - Top processes by **resident memory (RSS)** and **CPU**
  - Filter toggle: `python`, `python3`, `swift`, `node`, and any process name/path containing `mlx`
- **Thermal state**
  - `ProcessInfo.processInfo.thermalState` (Nominal/Fair/Serious/Critical)
- **Rolling charts**
  - Small rolling history buffer (minutes, not hours) to keep overhead low
- **Advanced Telemetry (Experimental)**
  - Optional IOReport (private API) toggle (best-effort; dynamically loaded)
  - Optional `powermetrics` instructions (requires `sudo`; never auto-run)

## Install & Run

### Requirements

- **macOS 15+** 
- **Xcode** : open the `.xcodeproj` and run the app

### Run from Xcode

1. Clone this repo.
2. Open `mlx-smi.xcodeproj` in Xcode.
3. Select the `mlx-smi` scheme and press **Run** (⌘R).
4. The app appears in the **menu bar** as **MLX-SMI**.

### Run from command line

Build:

```bash
xcodebuild -project "mlx-smi.xcodeproj" -scheme "mlx-smi" -configuration Release -destination "platform=macOS" build
```

Then launch the built `.app` from Xcode’s build products (or archive/export using Xcode).
