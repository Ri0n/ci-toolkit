#include <QGuiApplication>
#include <QMediaPlayer>
#include <QQmlEngine>
#include <QWebSocket>
#include <qt6keychain/keychain.h>

class Smoke : public QObject {
    Q_OBJECT
};

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    Smoke smoke;
    QMediaPlayer player;
    QQmlEngine engine;
    QWebSocket socket;
    QKeychain::ReadPasswordJob keychain(QStringLiteral("ci-toolkit-smoke"));
    keychain.setAutoDelete(false);
    return app.exec();
}

#include "main.moc"
