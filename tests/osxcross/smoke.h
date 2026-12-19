#pragma once
#include <QObject>
class Smoke : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int value READ value CONSTANT)
public:
    using QObject::QObject;
    int value() const;
};
