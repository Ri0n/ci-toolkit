#include <QApplication>
#include <QMediaPlayer>
#include <QQuickItem>
#include <QSvgRenderer>
#include <QWebSocket>

class Smoke : public QObject {
    Q_OBJECT
};

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    Smoke smoke;
    QMediaPlayer player;
    QQuickItem quickItem;
    QSvgRenderer svg;
    QWebSocket socket;
    return app.exec();
}

#include "main.moc"
