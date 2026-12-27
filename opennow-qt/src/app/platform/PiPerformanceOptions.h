#pragma once

#include <array>
#include <cstring>

namespace PiPerformanceOptions {

// Stable bit assignments in the device-local settings file.
// The environment variable names are part of the existing kiosk launch interface.
enum Flag : unsigned {
    WaylandMouse = 1u,
    OpaqueWindow = 2u,
    FastSdr = 4u,
    OpaqueVideo = 8u,
};
using Mask = unsigned;
inline constexpr Mask All = WaylandMouse | OpaqueWindow | FastSdr | OpaqueVideo;

struct Definition {
    Flag flag;
    const char *key;
    const char *environment;
};
inline constexpr std::array<Definition, 4> Definitions {{
    {WaylandMouse, "waylandMouse", "OPENNOW_PI_WAYLAND_ACCELERATED_MOUSE"},
    {OpaqueWindow, "opaqueWindow", "OPENNOW_PI_OPAQUE_WINDOW"},
    {FastSdr, "fastSdr", "OPENNOW_PI_FAST_SDR"},
    {OpaqueVideo, "opaqueVideo", "OPENNOW_PI_OPAQUE_VIDEO"}
}};

constexpr bool validMask(Mask mask) { return (mask & ~All) == 0; }

constexpr Mask effective(Mask saved, Mask overrides, Mask overrideValues)
{
    return ((saved & ~overrides) | (overrideValues & overrides)) & All;
}

// Only flags absent from the caller's environment may be injected. Never
// replace an explicit 0 (or 1), including when running existing kiosk scripts.
constexpr Mask toInject(Mask saved, Mask overrides)
{
    return effective(saved, overrides, 0);
}

constexpr const char *profile(Mask mask)
{
    return mask == 0 ? "standard" : mask == All ? "pi" : "custom";
}

constexpr Mask changed(Mask existing, Flag flag, bool enabled)
{
    return enabled ? existing | flag : existing & ~Mask(flag);
}

inline const Definition *definition(const char *key)
{
    if (!key) return nullptr;
    for (const auto &item : Definitions)
        if (std::strcmp(item.key, key) == 0) return &item;
    return nullptr;
}

} // namespace PiPerformanceOptions
