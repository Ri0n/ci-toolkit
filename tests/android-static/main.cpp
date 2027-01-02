#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QMediaPlayer>
#include <QMediaRecorder>

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    QMediaPlayer player;
    QMediaRecorder recorder;
    QQmlApplicationEngine engine;
    engine.loadFromModule("Smoke", "Main");
    return engine.rootObjects().isEmpty() ? 1 : app.exec();
}
