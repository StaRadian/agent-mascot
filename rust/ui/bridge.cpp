#include <QFile>
#include <cstring>
// Qt event loop, native tray and Wayland surface bindings. State lives in Rust.
#ifdef _WIN32
#include <QFileInfo>
#include <QSettings>
#include <qt_windows.h>
#else
#include <LayerShellQt/Window>
#endif
#include <QApplication>
#include <QAudioBuffer>
#include <QAudioBufferOutput>
#include <QAudioDevice>
#include <QAudioSink>
#include <QCryptographicHash>
#include <QDir>
#include <QDragEnterEvent>
#include <QFontDatabase>
#include <QKeyEvent>
#include <QLocalServer>
#include <QLocalSocket>
#include <QMediaDevices>
#include <QMediaPlayer>
#include <QMenu>
#include <QMimeData>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickWindow>
#include <QScreen>
#include <QStandardPaths>
#include <QSystemTrayIcon>
#include <QTimer>
#include <QVideoFrame>
#include <QVideoSink>
extern "C" const char *dispatch(const char *, const char *);
class Desktop : public QObject {
  Q_OBJECT
public:
  QPointer<QObject> drag;
  Q_INVOKABLE void trackDrag(QObject *object) { drag = object; }
  bool eventFilter(QObject *, QEvent *event) override {
    if (drag && event->type() == QEvent::KeyPress &&
        static_cast<QKeyEvent *>(event)->key() == Qt::Key_Escape) {
      QMetaObject::invokeMethod(drag, "cancelEdit");
      drag = nullptr;
      return true;
    }
    return false;
  }
  bool smokeMode = false;
  QPointer<QSystemTrayIcon> trayIcon;
  QIcon lightIcon, darkIcon;
  Q_INVOKABLE void updateIcons(bool windowDark, bool systemDark) {
    qApp->setWindowIcon(windowDark ? darkIcon : lightIcon);
    if (trayIcon)
      trayIcon->setIcon(systemDark ? darkIcon : lightIcon);
  }
  Q_INVOKABLE bool dropFixture(QQuickItem *item, QStringList paths) {
    if (!smokeMode || !item || !item->window())
      return false;
    auto w = item->window();
    const auto pt = item->mapToScene(item->boundingRect().center());
    QMimeData mime;
    QList<QUrl> urls;
    for (const auto &p : paths)
      urls << QUrl::fromLocalFile(p);
    mime.setUrls(urls);
    QDragEnterEvent enter(pt, Qt::CopyAction, &mime, Qt::LeftButton,
                          Qt::NoModifier);
    QApplication::sendEvent(w, &enter);
    QDragMoveEvent move(pt, Qt::CopyAction, &mime, Qt::LeftButton,
                        Qt::NoModifier);
    QApplication::sendEvent(w, &move);
    QDropEvent drop(pt, Qt::CopyAction, &mime, Qt::LeftButton, Qt::NoModifier);
    QApplication::sendEvent(w, &drop);
    return drop.isAccepted();
  }
  // Use buffers released by the *video player's own clock*. No second decoder,
  // independent seek timer or audio process. The decoder resamples for speed.
  Q_INVOKABLE bool amplify(QObject *obj, double gain, double rate) {
#ifdef _WIN32
    // Media Foundation uses QAudioOutput without the FFmpeg buffer tap.
    Q_UNUSED(obj)
    Q_UNUSED(gain)
    Q_UNUSED(rate)
    return false;
#else
    auto player = qobject_cast<QMediaPlayer *>(obj);
    if (!player || gain <= 1)
      return false;
    auto device = QMediaDevices::defaultAudioOutput();
    QAudioFormat output;
    output.setSampleRate(48000);
    output.setChannelCount(2);
    output.setSampleFormat(QAudioFormat::Int16);
    if (!smokeMode && !device.isFormatSupported(output))
      return false;
    QAudioFormat decoded = output;
    decoded.setSampleRate(qRound(output.sampleRate() / qBound(.25, rate, 3.)));
    auto tap = new QAudioBufferOutput(decoded, player);
    auto sink = smokeMode ? nullptr : new QAudioSink(device, output, tap);
    if (sink)
      sink->setBufferSize(output.bytesForDuration(120000));
    connect(tap, &QAudioBufferOutput::audioBufferReceived, tap,
            [gain, sink, player, decoded, stream = QPointer<QIODevice>{},
             last = qint64(-1)](const QAudioBuffer &b) mutable {
              if (!b.isValid() || b.format() != decoded)
                return;
              if (sink && (!stream || b.startTime() < last)) {
                sink->reset();
                stream = sink->start();
              }
              last = b.startTime();
              QByteArray bytes(b.byteCount(), Qt::Uninitialized);
              auto samples = reinterpret_cast<qint16 *>(bytes.data());
              for (int i = 0; i < b.sampleCount(); i++)
                samples[i] = qBound(
                    -32768, qRound(b.constData<qint16>()[i] * gain), 32767);
              if (stream)
                stream->write(bytes);
              else if (!sink)
                player->setProperty(
                    "testedAudioBuffers",
                    player->property("testedAudioBuffers").toInt() + 1);
            });
    player->setAudioBufferOutput(tap);
    return true;
#endif
  }
  Q_INVOKABLE int bufferCount(QObject *obj) {
    return obj->property("testedAudioBuffers").toInt();
  }
  Q_INVOKABLE QString call(QString op, QString data = "null") {
    return QString::fromUtf8(dispatch(op.toUtf8(), data.toUtf8()));
  }
  Q_INVOKABLE QString path(QUrl url) { return url.toLocalFile(); }
  Q_INVOKABLE QUrl url(QString path) {
    return path.isEmpty() ? QUrl() : QUrl::fromLocalFile(path);
  }
  Q_INVOKABLE void mirrorVideo(QVideoSink *source, QVideoSink *target) {
    if (!source || !target || source == target)
      return;
    connect(source, &QVideoSink::videoFrameChanged, target,
            &QVideoSink::setVideoFrame, Qt::UniqueConnection);
    target->setVideoFrame(source->videoFrame());
  }
  Q_INVOKABLE void activateAgent(QString agent) {
#ifdef _WIN32
    if (agent != "codex" && agent != "claude")
      return;
    EnumWindows(
        [](HWND hwnd, LPARAM param) -> BOOL {
          if (!IsWindowVisible(hwnd) || GetWindow(hwnd, GW_OWNER))
            return TRUE;
          DWORD pid = 0;
          GetWindowThreadProcessId(hwnd, &pid);
          HANDLE process =
              OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
          if (!process)
            return TRUE;
          wchar_t path[32768];
          DWORD length = 32768;
          bool ok = QueryFullProcessImageNameW(process, 0, path, &length);
          CloseHandle(process);
          if (!ok || QFileInfo(QString::fromWCharArray(path, length))
                             .baseName()
                             .toLower() != *reinterpret_cast<QString *>(param))
            return TRUE;
          if (IsIconic(hwnd))
            ShowWindow(hwnd, SW_RESTORE);
          SetForegroundWindow(hwnd);
          return FALSE;
        },
        reinterpret_cast<LPARAM>(&agent));
#else
    Q_UNUSED(agent)
#endif
  }
  Q_INVOKABLE void place(QWindow *w, const QString &device, int x, int y,
                         bool top, bool avoid) {
    auto s = qApp->primaryScreen();
    for (auto output : qApp->screens())
      if (output->name() == device) {
        s = output;
        break;
      }
    if (!w || !s)
      return;
#ifdef _WIN32
    Q_UNUSED(top)
#else
    const bool wayland = qApp->platformName().startsWith("wayland");
    const bool remap = wayland && w->isVisible() &&
                       LayerShellQt::Window::get(w)->screen() != s;
    if (remap)
      w->hide();
#endif
    w->setScreen(s);
    QRect rect = avoid ? s->availableGeometry() : s->geometry();
    x = qBound(0, x, qMax(0, rect.width() - w->width()));
    y = qBound(0, y, qMax(0, rect.height() - w->height()));
    QPoint pos = rect.topLeft() + QPoint(x, y);
#ifndef _WIN32
    if (wayland) {
      using L = LayerShellQt::Window;
      auto layer = L::get(w);
      layer->setScreen(s);
      layer->setScope("agent-mascot");
      layer->setKeyboardInteractivity(L::KeyboardInteractivityNone);
      layer->setLayer(top ? L::LayerOverlay : L::LayerTop);
      layer->setAnchors(L::Anchors(L::AnchorLeft) | L::AnchorTop);
      layer->setExclusiveZone(avoid ? 0 : -1);
      layer->setDesiredSize(w->size());
      layer->setMargins({x, y, 0, 0});
      if (remap)
        w->show();
      // Layer margins are double buffered. Static images need a surface commit.
      if (auto quick = qobject_cast<QQuickWindow *>(w); quick && w->isVisible())
        quick->update();
    } else
#endif
      w->setPosition(pos);
  }
signals:
  void restore();
};
#include "bridge.moc"
extern "C" int desktop(const char *base, bool hidden, bool smoke) {
  int argc = 1;
  char name[] = "agent-mascot";
  char *argv[] = {name, nullptr};
#ifdef _WIN32
  if (smoke)
    qInstallMessageHandler(
        [](QtMsgType, const QMessageLogContext &, const QString &msg) {
          QFile log("smoke.log");
          if (log.open(QIODevice::WriteOnly | QIODevice::Append))
            log.write(msg.toUtf8() + "\n");
        });
#endif
  QApplication app(argc, argv);
  app.setApplicationName("Agent Mascot");
#ifndef _WIN32
  if (!QStandardPaths::locate(QStandardPaths::ApplicationsLocation,
                              "agent-mascot.desktop")
           .isEmpty())
    app.setDesktopFileName("agent-mascot");
#endif
  Desktop bridge;
  app.installEventFilter(&bridge);
  bridge.smokeMode = smoke;
  QLocalServer instance;
  if (!smoke) {
#ifdef _WIN32
    QString socket = "agent-mascot-" + qEnvironmentVariable("USERNAME");
    instance.setSocketOptions(QLocalServer::UserAccessOption);
#else
    QString socket = qEnvironmentVariable("XDG_RUNTIME_DIR", QDir::homePath()) +
                     "/agent-mascot.socket";
#endif
    QLocalSocket client;
    client.connectToServer(socket);
    if (client.waitForConnected(300))
      return 0;
    QLocalServer::removeServer(socket);
    if (!instance.listen(socket))
      return 2;
    QObject::connect(&instance, &QLocalServer::newConnection, [&] {
      instance.nextPendingConnection()->deleteLater();
      emit bridge.restore();
    });
  }
  QString root = QString::fromUtf8(base) + "/ui/";
  auto fonts =
      QFontDatabase::applicationFontFamilies(QFontDatabase::addApplicationFont(
          root + "Fonts/NanumPenScript-Regular.ttf"));
  bridge.lightIcon = QIcon(root + "Branding/TrayLight.ico");
  bridge.darkIcon = QIcon(root + "Branding/TrayDark.ico");
  if (bridge.lightIcon.pixmap(24).isNull())
    bridge.lightIcon = QIcon(root + "Branding/mas-cat-black.png");
  if (bridge.darkIcon.pixmap(24).isNull())
    bridge.darkIcon = QIcon(root + "Branding/mas-cat.png");
  QMenu menu;
  menu.addAction("Agent Mascot", &bridge, &Desktop::restore);
  menu.addAction("종료 / Quit", &app, &QApplication::quit);
  QSystemTrayIcon tray(bridge.lightIcon);
  bridge.trayIcon = &tray;
  tray.setToolTip("Agent Mascot");
  tray.setContextMenu(&menu);
  QObject::connect(&tray, &QSystemTrayIcon::activated, [&](auto reason) {
    if (reason == QSystemTrayIcon::Trigger ||
        reason == QSystemTrayIcon::DoubleClick)
      emit bridge.restore();
  });
  bool useTray = !smoke && tray.isSystemTrayAvailable();
  if (smoke && app.platformName() != "offscreen")
    qInfo() << "Platform" << app.platformName() << "tray available"
            << tray.isSystemTrayAvailable();
  if (useTray)
    tray.show();
  app.setQuitOnLastWindowClosed(!useTray && !smoke);
  QQmlApplicationEngine engine;
  auto context = engine.rootContext();
  context->setContextProperty("native", &bridge);
  context->setContextProperty("pen", fonts.value(0, "Sans"));
  context->setContextProperty("inTray", useTray);
  context->setContextProperty("startHidden", hidden && useTray);
  context->setContextProperty("checking", smoke);
  engine.load(QUrl::fromLocalFile(root + "Main.qml"));
  if (engine.rootObjects().isEmpty())
    return 1;
  if (smoke) {
    auto win = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    QTimer::singleShot(700, [=] {
      win->grabWindow().save("dashboard.png");
      QMetaObject::invokeMethod(win, "exercise");
    });
    QTimer::singleShot(1750, [=] {
      win->grabWindow().save("dialog.png");
      for (auto w : qApp->topLevelWindows())
        if (w != win && w->isVisible())
          if (auto quick = qobject_cast<QQuickWindow *>(w))
            quick->grabWindow().save("mascot.png");
    });
    for (int i = 1; i <= 6; ++i) {
      QTimer::singleShot(1800 + 350 * i, [=] {
        QMetaObject::invokeMethod(win, "exerciseMore", Q_ARG(QVariant, i));
      });
      QTimer::singleShot(2000 + 350 * i, [=] {
        if (i < 6)
          win->grabWindow().save(QString("detail%1.png").arg(i));
        else
          QCoreApplication::exit(win->property("checkPassed").toBool() ? 0 : 3);
      });
    }
  }
  return app.exec();
}

extern "C" bool fileDigest(const char *path, char *bytes) {
  QFile f(QString::fromUtf8(path));
  QCryptographicHash sha(QCryptographicHash::Sha256);
  if (!f.open(QIODevice::ReadOnly) || !sha.addData(&f))
    return false;
  std::memcpy(bytes, sha.result().constData(), 32);
  return true;
}

#ifdef _WIN32
extern "C" bool windowsStartup(bool enabled) {
  QSettings run(
      "HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Run",
      QSettings::NativeFormat);
  if (enabled)
    run.setValue("AgentMascot",
                 QString("\"%1\" --tray")
                     .arg(QDir::toNativeSeparators(
                         QCoreApplication::applicationFilePath())));
  else
    run.remove("AgentMascot");
  run.sync();
  return run.status() == QSettings::NoError;
}
#endif
