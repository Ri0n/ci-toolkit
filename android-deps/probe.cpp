// SPDX-License-Identifier: MIT
#include <QtCrypto>
#include <QtPlugin>
#include <qt6keychain/keychain.h>

Q_IMPORT_PLUGIN(qca_android)

extern "C" Q_DECL_EXPORT void checkAndroidDependencies()
{
    QCA::Initializer init;
    QKeychain::ReadPasswordJob job(QStringLiteral("test"));
}
