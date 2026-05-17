// ============================================================
//  Water Tank IoT — Flutter App Entry Point
// ============================================================

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';

import 'screens/dashboard_screen.dart';
import 'screens/motor_control_screen.dart';
import 'screens/analytics_screen.dart';
import 'screens/energy_bill_screen.dart';
import 'screens/alerts_screen.dart';
import 'services/tank_service.dart';

// ── Supabase credentials ──────────────────────────────────────
const String SUPABASE_URL  = 'https://drohskjgaakvfbiippib.supabase.co';
const String SUPABASE_ANON = 'sb_publishable_IxzJX-sWXQintEWVbdN1Rg_CftjiT4b';

final FlutterLocalNotificationsPlugin localNotif =
    FlutterLocalNotificationsPlugin();

// Background FCM handler (top-level, required by Firebase)
@pragma('vm:entry-point')
Future<void> _firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Supabase init
  await Supabase.initialize(url: SUPABASE_URL, anonKey: SUPABASE_ANON);

  // Firebase init
  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundHandler);

  // Subscribe to FCM topic — matches what Edge Function sends to
  await FirebaseMessaging.instance.subscribeToTopic('watertank');

  // Local notifications setup
  const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
  const initSettings = InitializationSettings(android: androidSettings);
  await localNotif.initialize(initSettings);

  // Listen to foreground FCM messages
  FirebaseMessaging.onMessage.listen((RemoteMessage msg) {
    final n = msg.notification;
    if (n != null) {
      localNotif.show(
        0,
        n.title,
        n.body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'watertank_channel', 'Water Tank Alerts',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    }
  });

  runApp(const WaterTankApp());
}

class WaterTankApp extends StatelessWidget {
  const WaterTankApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => TankService()..startListening(),
      child: MaterialApp(
        title: 'Water Tank IoT',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF1565C0),
            brightness: Brightness.light,
          ),
          textTheme: GoogleFonts.poppinsTextTheme(),
          useMaterial3: true,
        ),
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF1565C0),
            brightness: Brightness.dark,
          ),
          textTheme: GoogleFonts.poppinsTextTheme(ThemeData.dark().textTheme),
          useMaterial3: true,
        ),
        home: const MainNav(),
      ),
    );
  }
}

// ── Bottom navigation shell ───────────────────────────────────
class MainNav extends StatefulWidget {
  const MainNav({super.key});
  @override
  State<MainNav> createState() => _MainNavState();
}

class _MainNavState extends State<MainNav> {
  int _index = 0;

  final List<Widget> _screens = const [
    DashboardScreen(),
    MotorControlScreen(),
    AnalyticsScreen(),
    EnergyBillScreen(),
    AlertsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.power_settings_new), label: 'Motor'),
          NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Analytics'),
          NavigationDestination(icon: Icon(Icons.electric_bolt), label: 'Energy'),
          NavigationDestination(icon: Icon(Icons.notifications), label: 'Alerts'),
        ],
      ),
    );
  }
}
