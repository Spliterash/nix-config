#include <QApplication>
#include <QByteArrayView>
#include <QCheckBox>
#include <QComboBox>
#include <QDialog>
#include <QDialogButtonBox>
#include <QDir>
#include <QFileDialog>
#include <QFileInfo>
#include <QFormLayout>
#include <QFrame>
#include <QHBoxLayout>
#include <QLabel>
#include <QLineEdit>
#include <QLocale>
#include <QPlainTextEdit>
#include <QProcess>
#include <QPushButton>
#include <QTextCursor>
#include <QVBoxLayout>

#include <algorithm>
#include <charconv>
#include <cmath>
#include <cstdint>
#include <limits>

extern "C" {
#include <libavutil/parseutils.h>
}

class ConversionDialog final : public QDialog {
public:
    bool busy = false;

    void reject() override {
        if (!busy)
            QDialog::reject();
    }
};

static double number(QByteArrayView value) {
    double result;
    const auto end = value.data() + value.size();
    const auto parsed = std::from_chars(value.data(), end, result);
    return parsed.ec == std::errc{} && parsed.ptr == end && std::isfinite(result) ? result : -1;
}

static double parseSeconds(const QString &text) {
    std::int64_t micros;
    return av_parse_time(&micros, text.toUtf8().constData(), 1) == 0 ? micros / 1e6 : -1;
}

static QString remainingTime(double seconds) {
    if (!(seconds >= 0 && seconds < static_cast<double>(std::numeric_limits<qint64>::max())))
        return QStringLiteral("—");
    const auto rounded = static_cast<qint64>(std::ceil(seconds));
    return QStringLiteral("≈ %1:%2:%3").arg(rounded / 3600, 2, 10, QChar('0'))
        .arg(rounded / 60 % 60, 2, 10, QChar('0')).arg(rounded % 60, 2, 10, QChar('0'));
}

int main(int argc, char **argv) {
    QApplication app(argc, argv);
    const auto args = app.arguments();
    if (args.size() != 2)
        return 2;

    const QString &input = args[1];
    const QDir directory = QFileInfo(input).absoluteDir();
    ConversionDialog dialog;
    dialog.setWindowTitle("Сконвертировать в MP4 (ffmp4)");
    dialog.resize(640, 0);
    auto *layout = new QVBoxLayout(&dialog);
    auto *fields = new QWidget;
    auto *form = new QFormLayout(fields);
    layout->addWidget(fields);

    auto *source = new QLineEdit(input);
    source->setReadOnly(true);
    form->addRow("Исходник", source);
    auto *output = new QLineEdit;
    output->setPlaceholderText("Рядом с исходником: *" FFMP4_OUTPUT_SUFFIX);
    auto *browse = new QPushButton("Выбрать…");
    auto *outputRow = new QHBoxLayout;
    outputRow->addWidget(output);
    outputRow->addWidget(browse);
    form->addRow("Сохранить как", outputRow);
    QObject::connect(browse, &QPushButton::clicked, &dialog, [&] {
        const auto path = QFileDialog::getSaveFileName(&dialog, "Сохранить MP4",
            output->text().isEmpty() ? directory.path() : directory.absoluteFilePath(output->text()),
            "Видео MP4 (*.mp4)", nullptr, QFileDialog::DontConfirmOverwrite);
        if (!path.isEmpty())
            output->setText(path.endsWith(".mp4", Qt::CaseInsensitive) ? path : path + ".mp4");
    });

    auto *resolution = new QComboBox;
    for (const auto *value : {"2160p", "1440p", "1080p", "720p", "480p", "360p", "240p"})
        resolution->addItem(value, value);
    resolution->addItem("Без изменения", "source");
    resolution->setCurrentIndex(resolution->findData(QStringLiteral(FFMP4_DEFAULT_RESOLUTION)));
    form->addRow("Целевое разрешение", resolution);

    const auto addOption = [form](const QString &label, const QString &hint) {
        auto *field = new QLineEdit;
        field->setPlaceholderText(hint);
        form->addRow(label, field);
        return field;
    };
    struct Option {
        const char *flag;
        const QLineEdit *field;
    };
    const auto device = qEnvironmentVariable("FFMP4_DEVICE");
    const auto *targetSize = addOption("Целевой размер (МБ)", "Например: 25,5");
    auto *videoBitrate = addOption("Видеобитрейт", FFMP4_DEFAULT_BITRATE);
    QObject::connect(targetSize, &QLineEdit::textChanged, videoBitrate, [videoBitrate](const QString &value) {
        videoBitrate->setEnabled(value.isEmpty());
    });
    const Option options[] = {
        {"--size", targetSize},
        {"-b", videoBitrate},
        {"-a", addOption("Аудиодорожка", QString("Дорожка %1, если есть").arg(FFMP4_DEFAULT_TRACK))},
        {"--fps", addOption(QString("Макс. FPS (1–%1)").arg(FFMP4_MAX_FPS), QString::number(FFMP4_MAX_FPS))},
        {"-d", addOption("Устройство VAAPI", device.isEmpty() ? QString(FFMP4_DEFAULT_DEVICE) : device)},
    };
    const auto *trimStart = addOption("Начало", "Например: 00:01:30");
    const auto *trimLength = addOption("Длительность", "Например: 30");
    const auto *trimEnd = addOption("Конец", "Например: 00:02:00");
    const Option extra[] = {
        {"-ss", trimStart}, {"-t", trimLength}, {"-to", trimEnd},
        {"-af", addOption("Аудиофильтр FFmpeg", "Например: volume=0.5")},
    };
    auto *metadata = new QPlainTextEdit;
    metadata->setPlaceholderText("Одна пара ключ=значение на строку, например: title=Видео");
    metadata->setFixedHeight(metadata->fontMetrics().lineSpacing() * 4);
    form->addRow("Метаданные", metadata);
    auto *overwrite = new QCheckBox("Перезаписать существующий MP4");
    form->addRow(overwrite);

    auto *feedback = new QFrame;
    feedback->setFrameShape(QFrame::StyledPanel);
    auto *feedbackLayout = new QVBoxLayout(feedback);
    auto *status = new QLabel;
    auto emphasis = status->font();
    emphasis.setBold(true);
    status->setFont(emphasis);
    feedbackLayout->addWidget(status);

    auto *stats = new QWidget;
    auto *statsLayout = new QHBoxLayout(stats);
    statsLayout->setContentsMargins(0, 0, 0, 0);
    const auto addMetric = [statsLayout, &emphasis](const QString &name) {
        auto *column = new QVBoxLayout;
        column->setSpacing(2);
        column->addWidget(new QLabel(name));
        auto *value = new QLabel;
        value->setAccessibleName(name);
        value->setFont(emphasis);
        column->addWidget(value);
        statsLayout->addLayout(column, 1);
        return value;
    };
    auto *percent = addMetric("Прогресс");
    auto *eta = addMetric("Осталось");
    auto *time = addMetric("Обработано");
    auto *frames = addMetric("Кадров");
    auto *speed = addMetric("Скорость");
    auto *size = addMetric("Размер MP4");
    feedbackLayout->addWidget(stats);

    auto *details = new QPlainTextEdit;
    details->setReadOnly(true);
    details->setAccessibleName("Диагностика ffmp4");
    details->setFixedHeight(details->fontMetrics().lineSpacing() * 4 + 8);
    feedbackLayout->addWidget(details);
    details->hide();
    feedback->hide();
    layout->addWidget(feedback);

    auto *buttons = new QDialogButtonBox;
    buttons->addButton("Закрыть", QDialogButtonBox::RejectRole);
    auto *convert = buttons->addButton("Конвертировать", QDialogButtonBox::AcceptRole);
    convert->setDefault(true);
    layout->addWidget(buttons);
    output->setFocus();
    QObject::connect(buttons, &QDialogButtonBox::rejected, &dialog, &QDialog::reject);

    QProcess process;
    process.setProgram(FFMP4_COMMAND);
    process.setWorkingDirectory(directory.path());
    QByteArray pending, log;
    double targetSeconds = 0, processedSeconds = -1, encodingSpeed = -1;
    const auto expectedDuration = [&](double sourceSeconds) {
        if (sourceSeconds <= 0)
            return 0.0;
        const double start = trimStart->text().isEmpty() ? 0 : parseSeconds(trimStart->text());
        if (start < 0)
            return 0.0;
        double end = sourceSeconds;
        if (!trimLength->text().isEmpty())
            end = std::min(end, start + parseSeconds(trimLength->text()));
        else if (!trimEnd->text().isEmpty())
            end = std::min(end, parseSeconds(trimEnd->text()));
        return std::max(0.0, end - start);
    };
    const auto readProgress = [&] {
        pending += process.readAllStandardOutput();
        const QByteArrayView data(pending);
        qsizetype start = 0;
        for (auto end = data.indexOf('\n', start); end != -1; end = data.indexOf('\n', start)) {
            const auto line = data.sliced(start, end - start);
            start = end + 1;
            const auto equals = line.indexOf('=');
            if (equals == -1)
                continue;
            const auto key = line.first(equals);
            const auto value = line.sliced(equals + 1).trimmed();
            if (value.isEmpty() || value == "N/A")
                continue;
            if (key == "source_duration") {
                targetSeconds = expectedDuration(number(value));
            } else if (key == "out_time_us") {
                processedSeconds = number(value) / 1e6;
            } else if (key == "out_time") {
                const auto dot = value.indexOf('.');
                time->setText(QString::fromLatin1(dot == -1 ? value : value.left(dot + 2)));
            } else if (key == "frame") {
                frames->setText(QString::fromLatin1(value));
            } else if (key == "speed") {
                encodingSpeed = value.endsWith('x') ? number(value.chopped(1).trimmed()) : -1;
                speed->setText(value.endsWith('x') ? QString::fromLatin1(value.chopped(1)) + QStringLiteral("×")
                                                   : QString::fromLatin1(value));
            } else if (key == "total_size") {
                qint64 bytes;
                const auto last = value.data() + value.size();
                const auto result = std::from_chars(value.data(), last, bytes);
                if (result.ec == std::errc{} && result.ptr == last && bytes >= 0)
                    size->setText(QLocale().formattedDataSize(bytes, 1));
            } else if (key == "progress") {
                status->setText(value == "end" ? QStringLiteral("Завершение…") : QStringLiteral("Конвертация"));
                if (targetSeconds > 0 && processedSeconds >= 0) {
                    const int done = std::min(99.0, processedSeconds / targetSeconds * 100);
                    percent->setText(QString::number(done) + '%');
                    const double left = targetSeconds - processedSeconds;
                    eta->setText(value == "continue" && encodingSpeed > 0 && left > 0
                        ? remainingTime(left / encodingSpeed) : QStringLiteral("—"));
                }
            }
        }
        pending.remove(0, start);
    };
    const auto readLog = [&] {
        log += process.readAllStandardError();
        if (log.size() > 8192)
            log.remove(0, log.size() - 8192);
    };
    const auto setBusy = [&](bool busy) {
        dialog.busy = busy;
        fields->setEnabled(!busy);
        buttons->setEnabled(!busy);
    };
    const auto showError = [&](const QString &message) {
        setBusy(false);
        status->setText("Не удалось сконвертировать видео");
        stats->hide();
        details->setPlainText(message);
        details->show();
        details->moveCursor(QTextCursor::End);
    };
    QObject::connect(&process, &QProcess::readyReadStandardOutput, &dialog, readProgress);
    QObject::connect(&process, &QProcess::readyReadStandardError, &dialog, readLog);
    QObject::connect(&process, &QProcess::errorOccurred, &dialog, [&](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            showError(process.errorString());
    });
    QObject::connect(&process, &QProcess::finished, &dialog, [&](int code, QProcess::ExitStatus exitStatus) {
        readProgress();
        readLog();
        if (exitStatus != QProcess::NormalExit || code != 0) {
            showError(log.isEmpty() ? process.errorString() : QString::fromLocal8Bit(log).replace('\r', '\n'));
            return;
        }
        status->setText("Готово — MP4 создан");
        percent->setText("100%");
        eta->setText("00:00:00");
        setBusy(false);
    });
    QObject::connect(convert, &QPushButton::clicked, &dialog, [&] {
        QStringList command {input};
        if (!output->text().isEmpty())
            command << directory.absoluteFilePath(output->text());
        command << "--progress" << "--resolution" << resolution->currentData().toString();
        if (overwrite->isChecked())
            command << "-y";
        const auto appendOptions = [&command](const auto &group) {
            for (const auto &option : group) {
                if (option.field->isEnabled() && !option.field->text().isEmpty())
                    command << option.flag << option.field->text();
            }
        };
        appendOptions(options);
        command << "--";
        appendOptions(extra);
        for (const auto &line : metadata->toPlainText().split('\n')) {
            if (!line.trimmed().isEmpty())
                command << "-metadata" << line;
        }

        pending.clear();
        log.clear();
        targetSeconds = 0;
        processedSeconds = encodingSpeed = -1;
        details->hide();
        stats->show();
        status->setText("Подготовка видео…");
        for (auto *metric : {percent, eta, time, frames, speed, size})
            metric->setText(QStringLiteral("—"));
        feedback->show();
        setBusy(true);
        process.setArguments(command);
        process.start();
    });

    dialog.exec();
}
