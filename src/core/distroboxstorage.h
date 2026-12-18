/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QStringList>
#include <QVariantMap>

namespace DistroboxStorage
{
/// Collects formatted sizes keyed by Distrobox's engine IDs. Run on a worker thread.
QVariantMap measure(const QStringList &engineIds, bool flatpak);
}
