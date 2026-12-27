// Standalone QtCore integration probe for isolated test profiles.
// Never run the write/corrupt commands against a real user's config directory.
#include "app/platform/PiPerformanceSettings.h"
#include <QCoreApplication>
#include <cstdlib>
#include <iostream>
#include <string>

using namespace PiPerformanceSettings;

static void check(bool condition, const char *message)
{
    if (!condition) {
        std::cerr << "FAIL: " << message << '\n';
        std::exit(1);
    }
}

int main(int argc, char **argv)
{
    check(argc > 1, "command required");
    const std::string mode = argv[1];
    // The probe must test the same early initialization used by OpenNOW.
    if (mode == "launch") initialize();
    QCoreApplication application(argc, argv);

    if (mode == "write") {
        check(argc == 3, "write expects one mask");
        const auto mask = unsigned(std::stoul(argv[2]));
        check(write(mask), "write preferences");
        check(read().valid && read().mask == mask, "read written preferences");
        check(!write(16), "reject invalid mask");
        check(read().mask == mask, "invalid write did not alter preference");
    } else if (mode == "corrupt") {
        auto settings = deviceSettings();
        settings.setFallbacksEnabled(false);
        settings.setValue(QStringLiteral("performance/mask"), QStringLiteral("not-a-mask"));
        settings.sync();
        check(settings.status() == QSettings::NoError, "simulate invalid stored value");
    } else if (mode == "launch") {
        check(argc == 7, "launch expects saved active overrides injected readOk");
        const auto &launch = state();
        check(launch.saved == std::stoul(argv[2]), "saved mask");
        check(launch.active == std::stoul(argv[3]), "active startup mask");
        check(launch.overrides == std::stoul(argv[4]), "override mask");
        check(launch.injected == std::stoul(argv[5]), "injected mask");
        check(launch.readOk == (std::stoul(argv[6]) != 0), "config read status");
        check(launch.applyOk, "startup flag application");
        auto restartEnv = QProcessEnvironment::systemEnvironment();
        stripInjected(restartEnv);
        for (const auto &item : Definitions) {
            const auto name = QString::fromLatin1(item.environment);
            check(restartEnv.contains(name) == bool(launch.overrides & item.flag),
                  "restart must preserve callers' overrides, never inherited injected flags");
            if (launch.injected & item.flag)
                check(qgetenv(item.environment) == QByteArrayLiteral("1"), "injected flag actually enabled");
            if (launch.overrides & item.flag)
                check(restartEnv.value(name) == QString::fromLocal8Bit(qgetenv(item.environment)),
                      "restart override value unchanged");
        }
    } else {
        check(false, "unknown command");
    }
    std::cout << "Pi preference " << mode << " test passed\n";
}
