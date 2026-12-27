#pragma once

// Opt-in, process-local counters for investigating Pi presentation cadence.
// No additional work beyond a cached environment check when disabled.
#include <array>
#include <atomic>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

namespace PiDiagnostics {
enum Field {
    Notify, NotifyCoalesced, GuiNotify, UpdateRequest, Prepare,
    AcquireOk, AcquireMiss, RecordOk, RecordMiss,
    SourceSubmitted, GeneratedSubmitted, AllSwaps, SourceSwaps, GeneratedSwaps,
    RelativeCalls, AbsoluteCalls, InputErrors,
    AcquireUs, RecordUs, PrepareUs, RelativeUs, AbsoluteUs,
    GapUnder12, Gap12to20, Gap20to25, Gap25to40, GapOver40,
    Count
};
inline constexpr std::array<const char *, Count> names {
    "notify", "coalesced", "gui_notify", "update_request", "prepare",
    "acquire_ok", "acquire_miss", "record_ok", "record_miss",
    "source_submit", "generated_submit", "all_swaps", "source_swap", "generated_swap",
    "relative_calls", "absolute_calls", "input_errors",
    "acquire_us_sum", "record_us_sum", "prepare_us_sum", "relative_us_sum", "absolute_us_sum",
    "gap_lt12", "gap_12_20", "gap_20_25", "gap_25_40", "gap_ge40"
};
inline bool enabled()
{
    static const bool value = [] {
        const char *env = std::getenv("OPENNOW_PI_DIAGNOSTICS");
        return env && std::strcmp(env, "1") == 0;
    }();
    return value;
}
inline std::array<std::atomic<std::uint64_t>, Count> counters{};
inline std::atomic<std::uint64_t> lastSourceSwapNs{0};
inline std::uint64_t nowNs()
{
    return std::chrono::duration_cast<std::chrono::nanoseconds>(
        std::chrono::steady_clock::now().time_since_epoch()).count();
}
inline void add(Field field, std::uint64_t amount = 1)
{
    if (enabled()) counters[field].fetch_add(amount, std::memory_order_relaxed);
}
class Timer {
public:
    explicit Timer(Field field) : m_field(field), m_start(enabled() ? nowNs() : 0) {}
    ~Timer() {
        if (m_start) add(m_field, (nowNs() - m_start) / 1000);
    }
    Timer(const Timer &) = delete;
    Timer &operator=(const Timer &) = delete;
private:
    Field m_field;
    std::uint64_t m_start;
};
inline void sourceSwap()
{
    if (!enabled()) return;
    add(SourceSwaps);
    const auto now = nowNs();
    const auto previous = lastSourceSwapNs.exchange(now, std::memory_order_relaxed);
    if (!previous || now <= previous) return;
    const auto gap = now - previous;
    add(gap < 12'000'000 ? GapUnder12 : gap < 20'000'000 ? Gap12to20
        : gap < 25'000'000 ? Gap20to25 : gap < 40'000'000 ? Gap25to40 : GapOver40);
}
using Snapshot = std::array<std::uint64_t, Count>;
inline Snapshot snapshot()
{
    Snapshot result{};
    for (std::size_t i = 0; i < result.size(); ++i)
        result[i] = counters[i].exchange(0, std::memory_order_relaxed);
    return result;
}
// GUI thread only. A delayed timer reports its actual elapsed interval rather
// than assuming exactly 1 second. Individual atomic counters can straddle a
// sampling boundary, so compare rates over several seconds.
inline void report(std::uint64_t generation, std::uint64_t decodedEpoch,
                   std::uint64_t decodedTotal, bool decodeValid,
                   bool relative, bool captured, bool rawInput)
{
    if (!enabled()) return;
    static std::uint64_t lastReport = 0, lastGeneration = 0;
    const auto now = nowNs();
    if (!lastReport || generation != lastGeneration) {
        snapshot();
        lastSourceSwapNs.store(0, std::memory_order_relaxed);
        lastReport = now;
        lastGeneration = generation;
        return;
    }
    const auto elapsed = now - lastReport;
    if (elapsed < 500'000'000) return;
    lastReport = now;
    const auto values = snapshot();
    // Compose one bounded log line rather than writing separate fields.
    char line[1536];
    int length = std::snprintf(line, sizeof(line),
        "pi-diag qt generation=%llu interval_ms=%.1f decode_valid=%d decode_epoch=%llu decoded_total=%llu relative=%d captured=%d raw_input=%d",
        static_cast<unsigned long long>(generation), double(elapsed) / 1e6, int(decodeValid),
        static_cast<unsigned long long>(decodedEpoch), static_cast<unsigned long long>(decodedTotal),
        int(relative), int(captured), int(rawInput));
    if (length < 0 || std::size_t(length) >= sizeof(line)) return;
    for (std::size_t i = 0; i < values.size(); ++i) {
        const int part = std::snprintf(line + length, sizeof(line) - std::size_t(length),
            " %s=%llu", names[i], static_cast<unsigned long long>(values[i]));
        if (part < 0 || std::size_t(part) >= sizeof(line) - std::size_t(length)) return;
        length += part;
    }
    std::fprintf(stderr, "%s\n", line);
}
inline void modeChange(bool relative)
{
    if (enabled())
        std::fprintf(stderr, "pi-diag input-mode relative=%d\n", int(relative));
}
} // namespace PiDiagnostics
