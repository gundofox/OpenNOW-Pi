#pragma once

#include "app/platform/PiPerformanceOptions.h"

#include <QByteArray>
#include <QLoggingCategory>
#include <QProcessEnvironment>
#include <QSettings>
#include <QString>

namespace PiPerformanceSettings {
using namespace PiPerformanceOptions;

struct Stored {
    Mask mask = 0;
    bool valid = true;
};

struct LaunchState {
    Mask saved = 0;
    Mask active = 0;
    Mask overrides = 0;
    Mask injected = 0;
    bool readOk = true;
    bool applyOk = true;
};

inline constexpr bool available()
{
#ifdef Q_OS_LINUX
    return true;
#else
    return false;
#endif
}

// Explicit INI format and names work before QApplication creation. Keep this
// hardware preference separate from cloud/core settings and the stock client.
inline QSettings deviceSettings()
{
    return QSettings(QSettings::IniFormat, QSettings::UserScope,
                     QStringLiteral("OpenCloudGaming"),
                     QStringLiteral("OpenNOW-Pi-Performance"));
}

inline Stored read()
{
    if (!available()) return {};
    auto settings = deviceSettings();
    settings.setFallbacksEnabled(false);
    settings.sync();
    bool ok = false;
    const auto mask = settings.value(QStringLiteral("performance/mask"), 0).toUInt(&ok);
    if (!ok || !validMask(mask) || settings.status() != QSettings::NoError)
        return {0, false};
    return {mask, true};
}

inline bool write(Mask mask)
{
    if (!available() || !validMask(mask)) return false;
    auto settings = deviceSettings();
    settings.setFallbacksEnabled(false);
    settings.setValue(QStringLiteral("performance/mask"), mask);
    settings.sync();
    return settings.status() == QSettings::NoError;
}

inline LaunchState &state()
{
    static LaunchState launch;
    return launch;
}

// Called once on the main thread before creating the Qt application, windows,
// pointer capture, native streamer or any rendering workers. It deliberately
// reuses the four proven flags instead of modifying any rendering algorithms.
inline void initialize()
{
    if (!available()) return;
    auto &launch = state();
    const auto stored = read();
    launch = {};
    launch.saved = stored.mask;
    launch.readOk = stored.valid;
    for (const auto &item : Definitions) {
        if (!qEnvironmentVariableIsSet(item.environment)) continue;
        launch.overrides |= item.flag;
        // Preserve the existing window flag's Qt integer parsing; the other
        // three flags have always required the literal string "1".
        const bool enabled = item.flag == OpaqueWindow
            ? qEnvironmentVariableIntValue(item.environment) == 1
            : qgetenv(item.environment) == QByteArrayLiteral("1");
        if (enabled) launch.active |= item.flag;
    }
    const auto wanted = toInject(launch.saved, launch.overrides);
    for (const auto &item : Definitions) {
        if (!(wanted & item.flag)) continue;
        if (qputenv(item.environment, QByteArrayLiteral("1"))) {
            launch.injected |= item.flag;
            launch.active |= item.flag;
        } else {
            launch.applyOk = false;
        }
    }
    qInfo("pi-performance saved_mask=%u active_mask=%u override_mask=%u injected_mask=%u read_ok=%d apply_ok=%d",
          launch.saved, launch.active, launch.overrides, launch.injected,
          int(launch.readOk), int(launch.applyOk));
}

// Built-in application restart normally inherits the current environment.
// Remove only the flags we injected (not a caller's explicit overrides), so
// the new process can apply newly saved preferences even after toggling off.
inline void stripInjected(QProcessEnvironment &environment)
{
    for (const auto &item : Definitions) {
        if (state().injected & item.flag)
            environment.remove(QString::fromLatin1(item.environment));
    }
}

} // namespace PiPerformanceSettings
