#include "Log.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLoggingCategory>
#include <QMutex>
#include <QMutexLocker>
#include <QStandardPaths>
#include <QTime>

Q_LOGGING_CATEGORY(lcApp, "intercom.app")
Q_LOGGING_CATEGORY(lcKiosks, "intercom.kiosks")
Q_LOGGING_CATEGORY(lcCall, "intercom.call")
Q_LOGGING_CATEGORY(lcRelay, "intercom.relay")

#ifdef Q_OS_WIN
#include <windows.h>

#include <cstdio>

namespace {
QtMessageHandler toDebugger = nullptr;
QFile logFile;
QMutex fileMutex;

/** "warning", "error" or "fatal" for the lines that need naming, an empty string for the rest. */
const char *level(QtMsgType type) {
    switch (type) {
        case QtWarningMsg: return "warning";
        case QtCriticalMsg: return "error";
        case QtFatalMsg: return "fatal";
        default: return "";
    }
}

/*
 * Every line goes to three places. To the standard error, so a terminal shows it as on Linux, and a
 * redirected one catches it. To the debugger, which is where Qt sends the log of an app started from the
 * menu, the tray or the Startup folder, and which is the only reader then. And to intercom.log next to
 * the settings file, which is the copy that works without a terminal or a debugger: warnings always,
 * what goes on with --verbose.
 */
void logEverywhere(QtMsgType type, const QMessageLogContext &context, const QString &message) {
    QByteArray line = QTime::currentTime().toString(QStringLiteral("hh:mm:ss")).toUtf8();
    if (context.category)
        line += ' ' + QByteArray(context.category);
    const char *what = level(type);
    if (what && *what)
        line += ' ' + QByteArray(what);
    line += ": " + message.toUtf8();

    line += '\n';
    std::fwrite(line.constData(), 1, line.size(), stderr);  // what a terminal, or a redirected file, shows
    std::fflush(stderr);
    if (!GetConsoleWindow() && toDebugger)  // no console to write to: Qt's own way is the debugger
        toDebugger(type, context, message);

    QMutexLocker guard(&fileMutex);
    if (!logFile.isOpen()) {
        QString name = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) +
                       QStringLiteral("/intercom-satellite/intercom.log");
        QDir().mkpath(QFileInfo(name).absolutePath());
        if (QFileInfo(name).size() > (1 << 20))
            QFile::remove(name);  // the app runs for weeks; keep the file small
        logFile.setFileName(name);
        if (!logFile.open(QIODevice::WriteOnly | QIODevice::Append | QIODevice::Text))
            return;
    }
    logFile.write(line);
    logFile.flush();
}
}  // namespace
#endif

void Log::setup(bool verbose) {
    qSetMessagePattern("%{time hh:mm:ss} %{if-category}%{category}: %{endif}%{message}");
    QLoggingCategory::setFilterRules(verbose ? QStringLiteral("intercom.*.debug=false")
                                             : QStringLiteral("intercom.*.debug=false\n"
                                                              "intercom.*.info=false"));
#ifdef Q_OS_WIN
    toDebugger = qInstallMessageHandler(logEverywhere);
#endif
}
