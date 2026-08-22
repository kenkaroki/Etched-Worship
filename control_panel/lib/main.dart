import 'dart:async';
import 'dart:io';
import 'package:path/path.dart' as path;
import 'package:window_manager/window_manager.dart';
import 'package:flutter/material.dart';

import 'package:control_pannel/controllers/files.dart' show canvasExecutable;
import 'package:control_pannel/screens/settings/audio_sync_setttings.dart';
import 'package:control_pannel/screens/settings/upload_custom_backgrounds.dart';
import 'package:control_pannel/screens/settings/settings.dart';
import 'package:control_pannel/themes/app_themes.dart';
import 'package:control_pannel/screens/create_display/create_display.dart';
import 'package:control_pannel/screens/Homes.dart';
import 'package:control_pannel/screens/music/music_page.dart';

Process? _canvasProcess;

Future<void> _launchCanvas() async {
  try {
    if (Platform.isWindows) {
      // No process groups on Windows; taskkill /T handles the tree later.
      _canvasProcess = await Process.start(
        canvasExecutable,
        [],
        mode: ProcessStartMode.normal,
      );
    } else {
      // Launch via setsid so canvas (and any children it spawns) land in
      // their own process group. That lets us kill the whole tree later
      // instead of just the direct child PID.
      _canvasProcess = await Process.start('setsid', [
        canvasExecutable,
      ], mode: ProcessStartMode.normal);
    }

    _canvasProcess!.exitCode.then((code) {
      debugPrint("Canvas exited with code $code");
      _canvasProcess = null;
    });
  } catch (e) {
    debugPrint("Failed to launch canvas: $e");
  }
}

Future<void> _closeCanvas() async {
  final proc = _canvasProcess;
  if (proc == null) return;
  _canvasProcess = null;

  try {
    // Ask nicely first, but don't wait long.
    proc.kill(ProcessSignal.sigterm);
    final exited = await proc.exitCode.timeout(
      const Duration(milliseconds: 300),
      onTimeout: () => -1,
    );

    if (exited == -1) {
      await _forceKillTree(proc.pid);
    }
  } catch (e) {
    debugPrint("Failed to close canvas: $e");
  }
}

Future<void> _forceKillTree(int pid) async {
  try {
    if (Platform.isWindows) {
      // /T kills the entire child tree, /F forces it.
      await Process.run('taskkill', ['/F', '/T', '/PID', '$pid']);
    } else {
      // pid here is setsid's PID, which is also the process group leader
      // since setsid put canvas (and its children) in that group.
      await Process.run('kill', ['-9', '-$pid']);
    }
  } catch (e) {
    debugPrint("Force kill failed: $e");
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await windowManager.ensureInitialized();

  await _launchCanvas();

  windowManager.setPreventClose(true);
  windowManager.addListener(_WindowListener());

  runApp(const MyApp());
}

class _WindowListener extends WindowListener {
  @override
  Future<void> onWindowClose() async {
    // Fire-and-forget: don't block window teardown on canvas cleanup.
    unawaited(_closeCanvas());
    await windowManager.destroy();
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Demo',
      theme: AppThemes.lightTheme,
      darkTheme: AppThemes.darkTheme,
      themeMode: ThemeMode.system,
      routes: {
        '/': (context) => Home(),
        '/AddDisplay': (context) => AddMedia(),
        '/Music': (context) => MusicPage(),
        '/settings': (context) => SettingsPage(),
        '/custom-background-upload': (context) => CustomBackgroundUploadPage(),
        '/audio-sync-settings': (context) => AudioSyncSettingsPage(),
      },
      initialRoute: '/',
      debugShowCheckedModeBanner: false,
    );
  }
}
