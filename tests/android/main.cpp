#include <QGuiApplication>
#include <QMediaPlayer>
#include <QQmlEngine>
#include <QWebSocket>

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
    return app.exec();
}

#include "main.moc"
