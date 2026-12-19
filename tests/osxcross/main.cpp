#include <QVariant>
#include "smoke.h"
int main() { Smoke smoke; return smoke.property("value").toInt() == 42 ? 0 : 1; }
