# Raspberry Pi performance options

This experimental, opt-in Linux feature preserves the Pi v1.0.8 renderer and
Wayland pointer changes. Select Settings > Stream > **Pi performance
(Experimental)** in the desktop interface or Settings > **Pi performance**
in console mode.

- **Standard** saves all four settings off (the default).
- **Pi optimised** saves all four on.
- A mixture of flags is displayed as **Custom**. The toggles show saved
  preferences; the profile status shows what was requested at startup.

Fully quit and reopen OpenNOW to apply saved changes. Settings are
device-local and are not tied to a GeForce NOW account. Select Standard to
reset them; the core's account/application settings reset does not clear them.
The values are stored in Qt's per-user INI settings, typically
`$XDG_CONFIG_HOME/OpenCloudGaming/OpenNOW-Pi-Performance.ini` (otherwise
`~/.config/OpenCloudGaming/OpenNOW-Pi-Performance.ini`). No config or other
user data belongs in Git.

| Preference | Existing environment override |
|---|---|
| Accelerated Wayland mouse input | OPENNOW_PI_WAYLAND_ACCELERATED_MOUSE |
| Opaque application window | OPENNOW_PI_OPAQUE_WINDOW |
| Optimised SDR rendering | OPENNOW_PI_FAST_SDR |
| Opaque video rendering | OPENNOW_PI_OPAQUE_VIDEO |

Explicit launch environment variables take precedence, including 0 to
force a feature off. Use an ordinary launch without these variables to
use saved settings. Changing a saved preference does not modify the
running session. Existing kiosk scripts can continue selecting flags as before.
Built-in application restarts remove the internally injected environment
variables from the child environment while retaining external overrides.
`OPENNOW_PI_DIAGNOSTICS` remains a separate command-line diagnostic flag.

Pi optimised does not alter the requested stream resolution, bitrate, codec or
frame rate. Accelerated mouse input is Wayland-specific and may change perceived
sensitivity. Optimised SDR skips final ordered dithering (minor differences are
possible). Renderer compatibility and fallback conditions are unchanged,
including exclusions for unsupported HDR, formats and upscaling.
The startup log line `pi-performance` describes requested features, not
compositor scanout or the actual per-frame material selected. The existing
`pi-diag render-path` line reports the selected video path.

## Standalone tests
The policy test requires only a C++20 compiler. The settings integration test
requires Qt 6 Core. Compile with the source include path:
`g++ -std=c++20 -I opennow-qt/src ...`. See the test source and run settings
tests only with a temporary XDG_CONFIG_HOME, never an actual profile.
