#include "app/platform/PiPerformanceOptions.h"
#include <cstdlib>
#include <iostream>

using namespace PiPerformanceOptions;

int main()
{
    int checks = 0;
    auto check = [&](bool condition, const char *message) {
        ++checks;
        if (!condition) {
            std::cerr << "FAIL: " << message << '\n';
            std::exit(1);
        }
    };
    for (Mask saved = 0; saved <= All; ++saved) {
        check(validMask(saved), "valid stored mask");
        check(std::strcmp(profile(saved), saved == 0 ? "standard" : saved == All ? "pi" : "custom") == 0, "profile");
        for (Mask overrides = 0; overrides <= All; ++overrides) {
            for (Mask values = 0; values <= All; ++values) {
                Mask expected = 0;
                for (const auto &item : Definitions) {
                    const auto flag = item.flag;
                    if ((overrides & flag) ? (values & flag) : (saved & flag)) expected |= flag;
                }
                check(effective(saved, overrides, values) == expected, "effective flags");
                check((toInject(saved, overrides) & overrides) == 0, "no explicit overrides overwritten");
                check(toInject(saved, overrides) == (saved & ~overrides), "inject only selected, absent flags");
            }
        }
        for (const auto &item : Definitions) {
            check(definition(item.key) == &item, "option key lookup");
            check(changed(saved, item.flag, true) == (saved | item.flag), "enable individual flag");
            check(changed(saved, item.flag, false) == (saved & ~Mask(item.flag)), "disable individual flag");
        }
    }
    check(!validMask(All + 1), "reject unsupported bits");
    check(!validMask(~Mask(0)), "reject invalid stored mask");
    check(definition("unknown") == nullptr, "reject unknown key");
    check(definition(nullptr) == nullptr, "reject missing key");
    std::cout << checks << " Pi performance policy checks passed\n";
}
