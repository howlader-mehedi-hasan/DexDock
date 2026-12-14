import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'ui/viewer_screen.dart';

void main() async
{
    WidgetsFlutterBinding.ensureInitialized();
    await windowManager.ensureInitialized();

    const windowOptions = WindowOptions(
        size: Size(1280, 720),
        minimumSize: Size(800, 600),
        center: true,
        backgroundColor: Colors.transparent,
        skipTaskbar: false,
        title: 'DexDock Viewer',
    );

    windowManager.waitUntilReadyToShow(
        windowOptions,
        () async
        {
            await windowManager.show();
            await windowManager.focus();
        },
    );

    runApp(const DexDockViewerApp());
}

class DexDockViewerApp extends StatelessWidget
{
    const DexDockViewerApp(
    {
        super.key,
    });

    @override
    Widget build(BuildContext context)
    {
        return MaterialApp(
            title: 'DexDock Viewer',
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
                brightness: Brightness.dark,
                scaffoldBackgroundColor: const Color(0xFF0F1117),
                primaryColor: const Color(0xFF2979FF),
                useMaterial3: true,
            ),
            home: const ViewerScreen(),
        );
    }
}

