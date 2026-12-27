#pragma once

#include <QDir>
#include <QFileInfo>
#include <QStandardPaths>
#include <QString>

inline QString mediaPicturesRoot()
{
    if (!qEnvironmentVariableIsSet("OPENNOW_PICTURES_DIR"))
        return QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
    const auto overridePath = qEnvironmentVariable("OPENNOW_PICTURES_DIR");
    if (overridePath.isEmpty()) return {};
    return QDir::cleanPath(QFileInfo(overridePath).absoluteFilePath());
}

inline QString mediaScreenshotsDirectory()
{
    const auto root = mediaPicturesRoot();
#ifdef OPENNOW_PI_FORK
    return root.isEmpty() ? QString{} : QDir(root).filePath(QStringLiteral("OpenNOW-Pi/Screenshots"));
#else
    return root.isEmpty() ? QString{} : QDir(root).filePath(QStringLiteral("OpenNOW/Screenshots"));
#endif
}

inline QString mediaRecordingsDirectory()
{
    const auto root = mediaPicturesRoot();
#ifdef OPENNOW_PI_FORK
    return root.isEmpty() ? QString{} : QDir(root).filePath(QStringLiteral("OpenNOW-Pi/Recordings"));
#else
    return root.isEmpty() ? QString{} : QDir(root).filePath(QStringLiteral("OpenNOW/Recordings"));
#endif
}
