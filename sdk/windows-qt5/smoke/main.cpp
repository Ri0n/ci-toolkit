#include <QApplication>
#include <QDebug>
#include <QSqlDatabase>
#include <QSslSocket>
#include <QSvgRenderer>
#include <openssl/ssl.h>
#include <zlib.h>

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    if (QString::fromLatin1(qVersion()) != QStringLiteral("5.15.19"))
        return 1;
    if (!QSslSocket::supportsSsl() || !QSslSocket::sslLibraryVersionString().startsWith(QStringLiteral("OpenSSL 3.")))
        return 2;
    if (!QSqlDatabase::isDriverAvailable(QStringLiteral("QSQLITE")))
        return 3;
    QSqlDatabase db = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"));
    db.setDatabaseName(QStringLiteral(":memory:"));
    if (!db.open())
        return 4;
    QSvgRenderer svg(QByteArrayLiteral("<svg xmlns='http://www.w3.org/2000/svg' width='10' height='10'/>"));
    if (!svg.isValid())
        return 5;
    SSL_CTX *context = SSL_CTX_new(TLS_method());
    if (!context)
        return 6;
    SSL_CTX_free(context);
    qInfo() << qVersion() << QSslSocket::sslLibraryVersionString() << zlibVersion();
    return 0;
}
