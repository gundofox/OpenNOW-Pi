#pragma once

#include <cstddef>
#include <cstdlib>
#include <cstring>

namespace PiRenderOptions {
inline constexpr std::size_t Stencil = 1;
inline constexpr std::size_t Opaque = 2;
inline constexpr std::size_t FastSdr = 4;
inline constexpr std::size_t PipelineCount = 8;

struct Options {
    bool fastSdr = false;
    bool opaque = false;
};
struct State {
    bool vulkan = false;
    bool sdrSource = false;
    bool sdr8Output = false;
    bool rgba8Source = false;
    bool plainSource = false;
    bool singleSample = false;
    bool fullyOpaque = false;
};

constexpr bool eligible(const State &s)
{
    return s.vulkan && s.sdrSource && s.sdr8Output && s.rgba8Source
        && s.plainSource && s.singleSample;
}

constexpr std::size_t requested(Options options, const State &state, bool stencil)
{
    const std::size_t base = stencil ? Stencil : 0;
    if (!eligible(state)) return base;
    return base | (options.fastSdr ? FastSdr : 0)
                | (options.opaque && state.fullyOpaque ? Opaque : 0);
}

// If an experimental pipeline could not be created, use the standard material
// with the same stencil state. A missing experiment must not blank the stream.
constexpr std::size_t withFallback(std::size_t desired, bool available)
{
    return available ? desired : (desired & Stencil);
}

constexpr bool buildVariant(std::size_t index, Options options, bool vulkan)
{
    if (index >= PipelineCount) return false;
    if (index <= Stencil) return true;
    if (!vulkan) return false;
    if ((index & FastSdr) && !options.fastSdr) return false;
    if ((index & Opaque) && !options.opaque) return false;
    return true;
}

inline const Options &environment()
{
    static const Options options = [] {
        Options value;
#if defined(__linux__)
        const char *fast = std::getenv("OPENNOW_PI_FAST_SDR");
        const char *opaque = std::getenv("OPENNOW_PI_OPAQUE_VIDEO");
        value.fastSdr = fast && std::strcmp(fast, "1") == 0;
        value.opaque = opaque && std::strcmp(opaque, "1") == 0;
#endif
        return value;
    }();
    return options;
}
} // namespace PiRenderOptions
