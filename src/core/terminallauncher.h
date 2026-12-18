/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#pragma once

#include <QString>
#include <QStringList>
#include <functional>

class QObject;
class QProcessEnvironment;

namespace TerminalLauncher
{
Q_REQUIRED_RESULT bool launch(const QString &command, const QString &workingDirectory, QObject *parent, const std::function<void(bool)> &onFinished = {});

/// Arguments for flatpak-spawn to probe a host executable from inside the sandbox.
/// Uses the POSIX shell builtin "command -v" because "which" is not installed on
/// every host, which silently prevented any terminal from being detected.
QStringList hostProbeArguments(const QString &executable);

/// Arguments for launching a graphical terminal on the host from the sandbox.
QStringList hostLaunchArguments(const QStringList &terminalArguments, const QProcessEnvironment &environment);
}
