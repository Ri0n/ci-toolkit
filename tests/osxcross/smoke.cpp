#include "smoke.h"
#include <qt6keychain/keychain.h>
int Smoke::value() const
{
    QKeychain::ReadPasswordJob job(QStringLiteral("ci-toolkit-smoke"));
    job.setAutoDelete(false);
    return job.autoDelete() ? 0 : 42;
}
