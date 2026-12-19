#include <QGuiApplication>
#include <QQmlEngine>
#include <QSqlDatabase>
int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    QQmlEngine engine;
    return QSqlDatabase::drivers().isEmpty();
}
