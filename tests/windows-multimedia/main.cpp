#include <QAudioBuffer>
#include <QAudioDecoder>
#include <QAudioFormat>
#include <QDataStream>
#include <QFile>
#include <QGuiApplication>
#include <QTemporaryDir>
#include <QTimer>
#include <QUrl>

int main(int argc, char **argv)
{
    qputenv("QT_MEDIA_BACKEND", "ffmpeg");
    QGuiApplication app(argc, argv);
    QTemporaryDir temp;
    if (!temp.isValid())
        return 1;
    const QString path = temp.filePath("synthetic.wav");
    QFile wav(path);
    if (!wav.open(QIODevice::WriteOnly))
        return 2;
    constexpr quint32 sampleRate = 16000;
    constexpr quint32 samples = sampleRate / 4;
    constexpr quint32 size = samples * sizeof(qint16);
    QDataStream out(&wav);
    out.setByteOrder(QDataStream::LittleEndian);
    out.writeRawData("RIFF", 4);
    out << quint32(36 + size);
    out.writeRawData("WAVEfmt ", 8);
    out << quint32(16) << quint16(1) << quint16(1) << sampleRate
        << quint32(sampleRate * 2) << quint16(2) << quint16(16);
    out.writeRawData("data", 4);
    out << size;
    for (quint32 i = 0; i < samples; ++i)
        out << qint16(i % 40 < 20 ? 1000 : -1000);
    wav.close();

    QAudioDecoder decoder;
    QAudioFormat format;
    format.setSampleRate(sampleRate);
    format.setChannelCount(1);
    format.setSampleFormat(QAudioFormat::Int16);
    decoder.setAudioFormat(format);
    qsizetype decoded = 0;
    QObject::connect(&decoder, &QAudioDecoder::bufferReady, &app, [&] {
        const auto buffer = decoder.read();
        if (buffer.isValid())
            decoded += buffer.byteCount();
    });
    QObject::connect(&decoder, &QAudioDecoder::finished, &app, [&] {
        qInfo("Decoded %lld bytes of synthetic PCM", static_cast<long long>(decoded));
        app.exit(decoded == size ? 0 : 3);
    });
    QTimer::singleShot(20000, &app, [&] {
        qCritical("FFmpeg decoder timed out: %s", qPrintable(decoder.errorString()));
        app.exit(4);
    });
    decoder.setSource(QUrl::fromLocalFile(path));
    QTimer::singleShot(0, &decoder, &QAudioDecoder::start);
    return app.exec();
}
