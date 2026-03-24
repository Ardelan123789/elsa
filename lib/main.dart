import 'dart:async';
import 'dart:convert';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:share_plus/share_plus.dart';
import 'package:liquid_pull_to_refresh/liquid_pull_to_refresh.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'admin_login.dart';
import 'models.dart';
import 'package:timezone/timezone.dart' as tz;
import 'firebase_options.dart';

// ============================================================
// ENTRY POINT
// ============================================================

/// Hintergrund-Handler — muss ein Top-Level (nicht in Klasse) sein
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {}
  // Das System zeigt die Benachrichtigung automatisch an wenn die App zu ist
}

// Feature 7: Global theme notifier
final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.system);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {
    // Already initialized (e.g. by native google-services plugin)
  }
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  // Feature 6: Initialize timezone data
  tz_data.initializeTimeZones();
  runApp(const ElsaEventsApp());
  // Initialize notification/messaging services after the app starts
  // to avoid blocking the UI on network/permission calls
  NotificationService.init();
  FirebaseMessagingService.init();
}

// ============================================================
// FARB-PALETTE
// ============================================================

const Color kPrimaryBlue = Color(0xFF003399);
const Color kPrimaryDark = Color(0xFF001A66);
const Color kPrimaryLight = Color(0xFF0055CC);
const Color kBackground = Color(0xFFF0F4FF);
const Color kTextPrimary = Color(0xFF0A1128);
const Color kTextSecondary = Color(0xFF6B7A99);

// ============================================================
// LIQUID GLASS
// ============================================================

class LiquidGlass extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius borderRadius;
  final double blurSigma;
  final Color tintColor;
  final double tintOpacity;

  const LiquidGlass({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.blurSigma = 18.0,
    this.tintColor = Colors.white,
    this.tintOpacity = 0.18,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                tintColor.withValues(alpha: tintOpacity + 0.08),
                tintColor.withValues(alpha: tintOpacity - 0.06),
              ],
            ),
            borderRadius: borderRadius,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.38),
              width: 1.2,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

// ============================================================
// FIREBASE MESSAGING SERVICE
// ============================================================

class FirebaseMessagingService {
  static Future<void> init() async {
    final messaging = FirebaseMessaging.instance;

    // Berechtigung anfragen (iOS + Android 13+)
    await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    // Zum Topic anmelden → Cloud Function sendet an dieses Topic
    await messaging.subscribeToTopic('elsa_events');

    // Foreground-Nachrichten (App ist offen) → als lokale Notification anzeigen
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final notification = message.notification;
      if (notification != null) {
        NotificationService.showNewEvent(
          notification.body ?? 'Neues ELSA Event verfügbar!',
        );
      }
    });
  }
}

// ============================================================
// LOKALER NOTIFICATION SERVICE (für Foreground-Nachrichten)
// ============================================================

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _plugin.initialize(
      const InitializationSettings(android: android, iOS: ios),
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  static Future<void> showNewEvent(String eventTitle) async {
    await _plugin.show(
      eventTitle.hashCode.abs(),
      '🎉 Neues ELSA Event!',
      eventTitle,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'elsa_events_channel',
          'ELSA Events',
          channelDescription: 'Benachrichtigungen für neue ELSA Vienna Events',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  // Feature 6: Schedule a reminder notification
  static Future<void> scheduleReminder(
      String eventTitle, DateTime scheduledTime) async {
    final tz.TZDateTime tzTime =
        tz.TZDateTime.from(scheduledTime, tz.local);
    await _plugin.zonedSchedule(
      eventTitle.hashCode.abs() + 1000,
      '⏰ Event Erinnerung',
      eventTitle,
      tzTime,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'elsa_reminders_channel',
          'Event Erinnerungen',
          channelDescription: 'Erinnerungen für ELSA Events',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }
}

// ============================================================
// APP — Feature 7: Dark Mode support
// ============================================================

class ElsaEventsApp extends StatelessWidget {
  const ElsaEventsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (_, mode, __) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'ELSA Events',
          theme: ThemeData(
            primaryColor: kPrimaryBlue,
            scaffoldBackgroundColor: kBackground,
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(seedColor: kPrimaryBlue),
          ),
          darkTheme: ThemeData(
            brightness: Brightness.dark,
            primaryColor: kPrimaryBlue,
            scaffoldBackgroundColor: const Color(0xFF111318),
            cardColor: const Color(0xFF1E2128),
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: kPrimaryBlue,
              brightness: Brightness.dark,
              surface: const Color(0xFF1E2128),
              onSurface: const Color(0xFFDDE1EA),
              primary: const Color(0xFF5B8DEF),
              secondary: const Color(0xFF4A7BD4),
            ),
            textTheme: const TextTheme(
              bodyMedium: TextStyle(color: Color(0xFFDDE1EA)),
              bodySmall: TextStyle(color: Color(0xFF9BA4B8)),
            ),
          ),
          themeMode: mode,
          home: const SplashScreen(),
        );
      },
    );
  }
}

// ============================================================
// SPLASH SCREEN — Feature 8: Check onboarding on init
// ============================================================

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        duration: const Duration(milliseconds: 1400), vsync: this);

    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut)));
    _controller.forward();
    Timer(const Duration(seconds: 3), () async {
      if (!mounted) return;
      // Feature 8: Check if onboarding has been done
      final prefs = await SharedPreferences.getInstance();
      final onboardingDone = prefs.getBool('onboarding_done') ?? false;
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        pageBuilder: (_, __, ___) =>
            onboardingDone ? const MainPage() : const OnboardingPage(),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 600),
      ));
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset('assets/image.png', fit: BoxFit.cover),
            SafeArea(
              child: Column(
                children: [
                  const Spacer(),
                  AnimatedBuilder(
                    animation: _controller,
                    builder: (_, child) =>
                        FadeTransition(opacity: _fadeAnim, child: child),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 48),
                      child: Column(
                        children: [
                          SizedBox(
                            width: 140,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                backgroundColor: Colors.white.withValues(alpha: 0.2),
                                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                                minHeight: 3,
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text('coded by Ardelan Özyurt & Niko Korez',
                              style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.45),
                                  fontSize: 11,
                                  letterSpacing: 0.4)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// ONBOARDING PAGE — Feature 8
// ============================================================

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<Map<String, dynamic>> _slides = [
    {
      'icon': Icons.gavel_rounded,
      'title': 'Moot Courts & Competitions',
      'desc':
          'Nimm an internationalen Wettbewerben teil und schärfe deine Rechtskenntnisse.',
      'colors': [const Color(0xFF2A0E7A), const Color(0xFF6C3CE1)],
    },
    {
      'icon': Icons.people_rounded,
      'title': 'Networking Events',
      'desc':
          'Triff Gleichgesinnte und erweitere dein professionelles Netzwerk in der Rechtswelt.',
      'colors': [const Color(0xFF004D45), const Color(0xFF00A896)],
    },
    {
      'icon': Icons.notifications_active_rounded,
      'title': 'Nie ein Event verpassen',
      'desc':
          'Aktiviere Push-Benachrichtigungen und bleib immer auf dem Laufenden.',
      'colors': [const Color(0xFF001A66), const Color(0xFF003399)],
    },
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_done', true);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      pageBuilder: (_, __, ___) => const MainPage(),
      transitionsBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
      transitionDuration: const Duration(milliseconds: 600),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: _slides.length,
            onPageChanged: (i) => setState(() => _currentPage = i),
            itemBuilder: (_, i) {
              final slide = _slides[i];
              final colors = slide['colors'] as List<Color>;
              return Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: colors,
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 36),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Spacer(flex: 2),
                        LiquidGlass(
                          borderRadius: BorderRadius.circular(60),
                          blurSigma: 16,
                          tintOpacity: 0.16,
                          padding: const EdgeInsets.all(32),
                          child: Icon(
                            slide['icon'] as IconData,
                            size: 72,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 48),
                        Text(
                          slide['title'] as String,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          slide['desc'] as String,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 16,
                            height: 1.5,
                          ),
                        ),
                        const Spacer(flex: 3),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          // Bottom controls
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(36, 0, 36, 40),
                child: Column(
                  children: [
                    // Page indicator dots
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(_slides.length, (i) {
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: _currentPage == i ? 24 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _currentPage == i
                                ? Colors.white
                                : Colors.white.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 32),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton(
                        onPressed: () {
                          if (_currentPage < _slides.length - 1) {
                            _pageController.nextPage(
                              duration: const Duration(milliseconds: 400),
                              curve: Curves.easeInOut,
                            );
                          } else {
                            _finish();
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: kPrimaryBlue,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          _currentPage < _slides.length - 1
                              ? 'Weiter'
                              : 'Los geht\'s',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// MAIN PAGE — Bottom Navigation
// ============================================================

class MainPage extends StatefulWidget {
  const MainPage({super.key});
  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int _selectedIndex = 1;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: const [
          _NewsTab(),
          DashboardPage(),
          _BookmarksTab(),
          _SettingsTab(),
        ],
      ),

      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (i) => setState(() => _selectedIndex = i),
        backgroundColor: isDark ? const Color(0xFF1E2128) : Colors.white,
        indicatorColor: kPrimaryBlue.withValues(alpha: 0.15),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.article_outlined),
            selectedIcon: Icon(Icons.article, color: kPrimaryBlue),
            label: 'News',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore, color: kPrimaryBlue),
            label: 'Entdecken',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmarks_outlined),
            selectedIcon: Icon(Icons.bookmarks, color: kPrimaryBlue),
            label: 'Lesezeichen',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings, color: kPrimaryBlue),
            label: 'Einstellungen',
          ),
        ],
      ),
    );
  }
}

// ============================================================
// DASHBOARD
// ============================================================

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  bool _isLoading = true;
  List<Map<String, String>> _events = [];
  final Set<String> _registeredUrls = {};
  List<Map<String, String>> _bookmarkedEvents = [];
  Timer? _refreshTimer;

  // Feature 4: Search controller
  final TextEditingController _searchController = TextEditingController();

// Feature 9: LiquidPullToRefresh key
  final GlobalKey<LiquidPullToRefreshState> _refreshKey =
      GlobalKey<LiquidPullToRefreshState>();

  static const Map<String, Color> _categoryColors = {
    'Moot Court': Color(0xFF6C3CE1),
    'Praktikum': Color(0xFF0055B8),
    'Meet & Greet': Color(0xFF00A896),
    'Artikel': Color(0xFF1976D2),
  };

  static const Map<String, IconData> _categoryIcons = {
    'Moot Court': Icons.gavel_rounded,
    'Praktikum': Icons.work_outline_rounded,
    'Meet & Greet': Icons.people_outline_rounded,
    'Artikel': Icons.article_outlined,
  };

  @override
  void initState() {
    super.initState();
    _loadEvents();
    _loadBookmarks();
    _loadRegistered();
    // Feature 4: Listen to search changes
    _searchController.addListener(() => setState(() {}));
    // Fallback-Check alle 30 Min 
    _refreshTimer =
        Timer.periodic(const Duration(minutes: 30), (_) => _loadEvents());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadEvents({bool showSnackbar = false}) async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    // Zuerst Firestore-Events laden
    List<Map<String, String>> firestoreEvents = [];
    try {
      // Alle articles laden, Filter in Dart (case-insensitive)
      final snapshot = await FirebaseFirestore.instance
          .collection('articles')
          .get();

      debugPrint('Firestore: ${snapshot.docs.length} Dokumente gefunden');

      firestoreEvents = snapshot.docs
          .map((doc) {
            try {
              final d = doc.data();
              final type = ((d['type'] ?? '') as String).toLowerCase();
              final tags = List<String>.from(d['tags'] ?? []);
              String defaultCategory = type == 'article' ? 'Artikel' : 'Meet & Greet';
              DateTime? date;
              try {
                if (d['date'] != null) {
                  date = (d['date'] as Timestamp).toDate();
                }
              } catch (_) {}
              String dateStr = 'Details folgen';
              if (date != null) {
                dateStr =
                    '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';
              }
              return <String, String>{
                'category': tags.isNotEmpty ? tags.first : defaultCategory,
                'title': '${d['title'] ?? ''}',
                'location': '${d['location'] ?? ''}',
                'date': dateStr,
                'url': '${d['eventURL'] ?? ''}',
                'body': '${d['body'] ?? ''}',
                'summary': '${d['summary'] ?? ''}',
                'author': '${d['author'] ?? ''}',
                'authorImageURL': '${d['authorImageURL'] ?? ''}',
                'imageURL': '${d['imageURL'] ?? ''}',
              };
            } catch (e) {
              debugPrint('Fehler bei Dokument ${doc.id}: $e');
              return null;
            }
          })
          .whereType<Map<String, String>>()
          .where((e) => e['title']!.isNotEmpty)
          .toList();

      debugPrint('Firestore: ${firestoreEvents.length} Events nach Filter');

      // Lokal nach Datum sortieren (früher zuerst)
      firestoreEvents.sort((a, b) => a['date']!.compareTo(b['date']!));
    } catch (e) {
      debugPrint('Firestore Fehler: $e');
    }

    if (!mounted) return;

    setState(() {
      _events = firestoreEvents;
      _isLoading = false;
    });

    if (showSnackbar && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('✓ ${firestoreEvents.length} Event(s) geladen.'),
        backgroundColor: Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
    }
  }

  List<Map<String, String>> get _filteredEvents {
    var events = _events;

    final query = _searchController.text.trim().toLowerCase();
    if (query.isNotEmpty) {
      events = events
          .where((e) =>
              (e['title'] ?? '').toLowerCase().contains(query) ||
              (e['location'] ?? '').toLowerCase().contains(query))
          .toList();
    }

    return events;
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Link konnte nicht geöffnet werden.')));
      }
    }
  }

  Future<bool> _handleRegister(Map<String, String> event) async {
    _openUrl(event['url']!); // Browser sofort öffnen
    if (!mounted) return false;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Anmeldung abgeschlossen?'),
        content: const Text(
            'Hast du dich auf der Website erfolgreich angemeldet?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Nein, noch nicht'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ja, angemeldet!'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      setState(() => _registeredUrls.add(event['url']!));
      _saveRegistered();
      return true;
    }
    return false;
  }

  Future<void> _loadBookmarks() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('bookmarked_events');
    if (raw != null && mounted) {
      final decoded = jsonDecode(raw) as List;
      setState(() {
        _bookmarkedEvents = decoded
            .map<Map<String, String>>((e) => Map<String, String>.from(e as Map))
            .toList();
      });
    }
  }

  Future<void> _saveBookmarks() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('bookmarked_events', jsonEncode(_bookmarkedEvents));
  }

  Future<void> _loadRegistered() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('registered_urls') ?? [];
    if (mounted) setState(() => _registeredUrls.addAll(list));
  }

  Future<void> _saveRegistered() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('registered_urls', _registeredUrls.toList());
  }

  void _toggleBookmark(Map<String, String> event) {
    final url = event['url']!;
    setState(() {
      if (_bookmarkedEvents.any((e) => e['url'] == url)) {
        _bookmarkedEvents.removeWhere((e) => e['url'] == url);
      } else {
        _bookmarkedEvents.add(Map<String, String>.from(event));
      }
    });
    _saveBookmarks();
  }

  bool _isBookmarked(String url) =>
      _bookmarkedEvents.any((e) => e['url'] == url);

  @override
  Widget build(BuildContext context) {
    final events = _filteredEvents;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF111318) : kBackground;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: bgColor,
        // Feature 9: LiquidPullToRefresh
        body: LiquidPullToRefresh(
          key: _refreshKey,
          onRefresh: () => _loadEvents(showSnackbar: true),
          color: kPrimaryBlue,
          backgroundColor: Colors.white,
          height: 80,
          animSpeedFactor: 2,
          showChildOpacityTransition: false,
          child: CustomScrollView(
            slivers: [
              // ---- HERO HEADER ----
              SliverAppBar(
                expandedHeight: 210,
                pinned: true,
                stretch: true,
                backgroundColor: kPrimaryBlue,
                elevation: 0,
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.pin,
                  background: _buildHeader(events),
                ),
                title: const Text('ELSA Events',
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18)),
                actions: [
                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      ),
                    ),
                ],
              ),

              SliverToBoxAdapter(child: _buildFilterSection()),

              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Aktuelle Events',
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : kTextPrimary)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: kPrimaryBlue.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text('${events.length} Events',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: kPrimaryBlue)),
                      ),
                    ],
                  ),
                ),
              ),

              if (_isLoading && _events.isEmpty)
                const SliverFillRemaining(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(color: kPrimaryBlue),
                        SizedBox(height: 16),
                        Text('Events werden geladen...',
                            style: TextStyle(color: kTextSecondary)),
                      ],
                    ),
                  ),
                )
              else if (events.isEmpty)
                const SliverFillRemaining(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.event_busy_rounded, size: 48, color: kTextSecondary),
                        SizedBox(height: 12),
                        Text('Keine Events gefunden.',
                            style: TextStyle(color: kTextSecondary)),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (_, i) => _buildEventCard(events[i]),
                      childCount: events.length,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(List<Map<String, String>> events) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [kPrimaryDark, kPrimaryBlue, kPrimaryLight],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text('Willkommen zurück 👋',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.7), fontSize: 14)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterSection() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Search bar
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: TextField(
              controller: _searchController,
              style: TextStyle(
                  color: isDark ? Colors.white : kTextPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Events suchen...',
                hintStyle: TextStyle(
                    color: isDark ? Colors.white38 : kTextSecondary,
                    fontSize: 14),
                prefixIcon: Icon(Icons.search_rounded,
                    color: isDark ? Colors.white54 : kTextSecondary, size: 20),
                suffixIcon: _searchController.text.isNotEmpty
                    ? GestureDetector(
                        onTap: () => _searchController.clear(),
                        child: Icon(Icons.close_rounded,
                            color: isDark ? Colors.white54 : kTextSecondary,
                            size: 18),
                      )
                    : null,
                filled: true,
                fillColor: isDark
                    ? Colors.white.withValues(alpha: 0.07)
                    : Colors.white,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(
                      color: isDark ? Colors.white12 : Colors.grey.shade200),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide:
                      const BorderSide(color: kPrimaryBlue, width: 1.5),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }


  Widget _buildEventCard(Map<String, String> event) {
    final category = event['category']!;
    final url = event['url']!;
    final color = _categoryColors[category] ?? kPrimaryBlue;
    final icon = _categoryIcons[category] ?? Icons.event_rounded;
    final isRegistered = _registeredUrls.contains(url);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      // Feature 2: Tap card body to open EventDetailPage
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => EventDetailPage(
              event: event,
              isBookmarked: _isBookmarked(url),
              onToggleBookmark: () => _toggleBookmark(event),
              onRegister: () => _handleRegister(event),
              isRegistered: isRegistered,
            ),
          ),
        ).then((_) => setState(() {}));
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [const Color(0xFF111B38), const Color(0xFF0C1428)]
                : [Colors.white, const Color(0xFFF4F8FF)],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : color.withValues(alpha: 0.14),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
                color: color.withValues(alpha: isDark ? 0.22 : 0.13),
                blurRadius: 28,
                offset: const Offset(0, 10)),
            BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                blurRadius: 8,
                offset: const Offset(0, 3)),
            // Specular highlight — iOS glass characteristic
            BoxShadow(
                color: Colors.white.withValues(alpha: isDark ? 0.03 : 0.75),
                blurRadius: 1,
                offset: const Offset(-1, -1)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Column(
            children: [
              Container(
                height: 4,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      colors: [color, color.withValues(alpha: 0.45)]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // Feature 2: Hero widget on icon container
                        Hero(
                          tag: 'event_icon_$url',
                          child: Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(icon, color: color, size: 18),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(category,
                              style: TextStyle(
                                  color: color,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold)),
                        ),
                        const Spacer(),
                        if (isRegistered) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.green.shade200),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check_circle_rounded,
                                    color: Colors.green.shade600, size: 13),
                                const SizedBox(width: 4),
                                Text('Angemeldet',
                                    style: TextStyle(
                                        color: Colors.green.shade700,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        // Bookmark button should NOT navigate to detail
                        GestureDetector(
                          onTap: () => _toggleBookmark(event),
                          behavior: HitTestBehavior.opaque,
                          child: _BookmarkButton(
                            isBookmarked: _isBookmarked(url),
                            color: color,
                            onTap: () => _toggleBookmark(event),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(event['title']!,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : kTextPrimary,
                            height: 1.35)),
                    const SizedBox(height: 14),
                    Row(children: [
                      Icon(Icons.location_on_outlined,
                          size: 14,
                          color: isDark ? Colors.white54 : kTextSecondary),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(event['location']!,
                            style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white54 : kTextSecondary),
                            overflow: TextOverflow.ellipsis),
                      ),
                    ]),
                    const SizedBox(height: 5),
                    Row(children: [
                      Icon(Icons.calendar_today_outlined,
                          size: 14,
                          color: isDark ? Colors.white54 : kTextSecondary),
                      const SizedBox(width: 4),
                      Text(event['date']!,
                          style: TextStyle(
                              fontSize: 13,
                              color: isDark ? Colors.white54 : kTextSecondary)),
                    ]),
                    if (url.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: isRegistered
                                  ? [Colors.green.shade500, Colors.green.shade600]
                                  : [color, color.withValues(alpha: 0.78)],
                            ),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                              width: 1.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: (isRegistered ? Colors.green : color)
                                    .withValues(alpha: 0.35),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(13),
                              onTap: isRegistered ? null : () => _handleRegister(event),
                              child: Center(
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: isRegistered
                                      ? [
                                          const Icon(Icons.check_rounded,
                                              color: Colors.white, size: 18),
                                          const SizedBox(width: 8),
                                          const Text('Angemeldet',
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14)),
                                        ]
                                      : [
                                          const Text('Jetzt anmelden',
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14)),
                                          const SizedBox(width: 6),
                                          const Icon(Icons.arrow_forward_rounded,
                                              color: Colors.white, size: 16),
                                        ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// LESEZEICHEN BUTTON – animierter Lesezeichen-Button
// ============================================================

class _BookmarkButton extends StatefulWidget {
  final bool isBookmarked;
  final Color color;
  final VoidCallback onTap;

  const _BookmarkButton({
    required this.isBookmarked,
    required this.color,
    required this.onTap,
  });

  @override
  State<_BookmarkButton> createState() => __BookmarkButtonState();
}

class __BookmarkButtonState extends State<_BookmarkButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.45), weight: 35),
      TweenSequenceItem(tween: Tween(begin: 1.45, end: 0.80), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.80, end: 1.08), weight: 20),
      TweenSequenceItem(tween: Tween(begin: 1.08, end: 1.0), weight: 15),
    ]).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _handleTap() {
    _ctrl.forward(from: 0);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _handleTap,
      child: AnimatedBuilder(
        animation: _scale,
        builder: (_, child) => Transform.scale(scale: _scale.value, child: child),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.isBookmarked
                ? widget.color.withValues(alpha: 0.12)
                : Colors.transparent,
            border: Border.all(
              color: widget.isBookmarked
                  ? widget.color
                  : Colors.grey.shade300,
              width: 1.5,
            ),
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, anim) =>
                ScaleTransition(scale: anim, child: child),
            child: Icon(
              widget.isBookmarked
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              key: ValueKey(widget.isBookmarked),
              color: widget.isBookmarked ? widget.color : Colors.grey.shade400,
              size: 20,
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// EVENT DETAIL PAGE — Feature 2
// ============================================================

class EventDetailPage extends StatefulWidget {
  final Map<String, String> event;
  final bool isBookmarked;
  final VoidCallback onToggleBookmark;
  final Future<bool> Function() onRegister;
  final bool isRegistered;

  const EventDetailPage({
    super.key,
    required this.event,
    required this.isBookmarked,
    required this.onToggleBookmark,
    required this.onRegister,
    required this.isRegistered,
  });

  @override
  State<EventDetailPage> createState() => _EventDetailPageState();
}

class _EventDetailPageState extends State<EventDetailPage> {
  late bool _isBookmarked;
  late bool _isRegistered;

  static const Map<String, Color> _categoryColors = {
    'Moot Court': Color(0xFF6C3CE1),
    'Praktikum': Color(0xFF0055B8),
    'Meet & Greet': Color(0xFF00A896),
    'Artikel': Color(0xFF1976D2),
  };

  static const Map<String, IconData> _categoryIcons = {
    'Moot Court': Icons.gavel_rounded,
    'Praktikum': Icons.work_outline_rounded,
    'Meet & Greet': Icons.people_outline_rounded,
    'Artikel': Icons.article_outlined,
  };

  @override
  void initState() {
    super.initState();
    _isBookmarked = widget.isBookmarked;
    _isRegistered = widget.isRegistered;
  }

  Color get _color =>
      _categoryColors[widget.event['category']] ?? kPrimaryBlue;

  IconData get _icon =>
      _categoryIcons[widget.event['category']] ?? Icons.event_rounded;

  // Feature 1: Add to calendar
  void _addToCalendar() {
    final startDate = DateTime.now().add(const Duration(days: 7));
    final endDate = startDate.add(const Duration(hours: 2));
    final calEvent = Event(
      title: widget.event['title'] ?? '',
      description: 'ELSA Event – ${widget.event['category'] ?? ''}',
      location: widget.event['location'] ?? '',
      startDate: startDate,
      endDate: endDate,
    );
    Add2Calendar.addEvent2Cal(calEvent);
  }

  // Feature : Erinnern
  void _showReminderSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Erinnerung setzen',
                  style: TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('Wann möchtest du erinnert werden?',
                  style: TextStyle(
                      color: Colors.grey.shade600, fontSize: 14)),
              const SizedBox(height: 20),
              ...[
                ('In 1 Stunde', const Duration(hours: 1)),
                ('In 1 Tag', const Duration(days: 1)),
                ('In 3 Tagen', const Duration(days: 3)),
              ].map((item) {
                final (label, dur) = item;
                return ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.alarm_rounded, color: _color, size: 20),
                  ),
                  title: Text(label,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final scheduledTime = DateTime.now().add(dur);
                    await NotificationService.scheduleReminder(
                      widget.event['title'] ?? '',
                      scheduledTime,
                    );
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text('Erinnerung gesetzt: $label'),
                        backgroundColor: Colors.green.shade700,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ));
                    }
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.event['url'] ?? '';
    final title = widget.event['title'] ?? '';
    final location = widget.event['location'] ?? '';
    final date = widget.event['date'] ?? '';
    final category = widget.event['category'] ?? '';
    final body = widget.event['body'] ?? '';
    final summary = widget.event['summary'] ?? '';
    final author = widget.event['author'] ?? '';
    final authorImageURL = widget.event['authorImageURL'] ?? '';
    final imageURL = widget.event['imageURL'] ?? '';

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: imageURL.isNotEmpty ? 320 : 280,
            pinned: true,
            stretch: true,
            backgroundColor: _color,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_rounded, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
            actions: [
              _BookmarkButton(
                isBookmarked: _isBookmarked,
                color: Colors.white,
                onTap: () {
                  setState(() => _isBookmarked = !_isBookmarked);
                  widget.onToggleBookmark();
                },
              ),
              const SizedBox(width: 12),
            ],
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.parallax,
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (imageURL.isNotEmpty)
                    Image.network(imageURL, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(color: _color)),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          _color.withValues(alpha: imageURL.isNotEmpty ? 0.85 : 1.0),
                        ],
                      ),
                    ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 60, 24, 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (imageURL.isEmpty)
                            Hero(
                              tag: 'event_icon_$url',
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Icon(_icon, color: Colors.white, size: 36),
                              ),
                            ),
                          if (imageURL.isEmpty) const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(category,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold)),
                          ),
                          const SizedBox(height: 12),
                          Text(title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                height: 1.3,
                              )),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Autor
                  if (author.isNotEmpty) ...[
                    Row(
                      children: [
                        if (authorImageURL.isNotEmpty)
                          CircleAvatar(
                            radius: 20,
                            backgroundImage: NetworkImage(authorImageURL),
                            onBackgroundImageError: (_, __) {},
                          )
                        else
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: _color.withValues(alpha: 0.15),
                            child: Icon(Icons.person_rounded, color: _color, size: 20),
                          ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Autor', style: TextStyle(fontSize: 11, color: kTextSecondary, fontWeight: FontWeight.w600)),
                            Text(author, style: const TextStyle(fontSize: 14, color: kTextPrimary, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                  ],
                  // Zusammenfassung
                  if (summary.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: _color.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _color.withValues(alpha: 0.15)),
                      ),
                      child: Text(summary,
                          style: TextStyle(fontSize: 15, color: kTextPrimary, fontStyle: FontStyle.italic, height: 1.5)),
                    ),
                    const SizedBox(height: 20),
                  ],
                  // Details section
                  const Text('Details',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kTextPrimary)),
                  const SizedBox(height: 16),
                  if (location.isNotEmpty) ...[
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(Icons.location_on_rounded, color: _color, size: 20),
                        ),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Ort', style: TextStyle(fontSize: 11, color: kTextSecondary, fontWeight: FontWeight.w600)),
                            Text(location, style: const TextStyle(fontSize: 15, color: kTextPrimary, fontWeight: FontWeight.w500)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (date.isNotEmpty) ...[
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(Icons.calendar_today_rounded, color: _color, size: 20),
                        ),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Datum', style: TextStyle(fontSize: 11, color: kTextSecondary, fontWeight: FontWeight.w600)),
                            Text(date, style: const TextStyle(fontSize: 15, color: kTextPrimary, fontWeight: FontWeight.w500)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                  // Body / Inhalt
                  if (body.isNotEmpty) ...[
                    const Text('Inhalt',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kTextPrimary)),
                    const SizedBox(height: 12),
                    Text(body,
                        style: const TextStyle(fontSize: 15, color: kTextPrimary, height: 1.65)),
                    const SizedBox(height: 32),
                  ],
                  // Aktions-Buttons
                  Row(
                    children: [
                      Expanded(
                        child: _ActionButton(
                          icon: Icons.share_rounded,
                          label: 'Teilen',
                          color: _color,
                          onTap: () {
                            SharePlus.instance.share(ShareParams(
                              text: url.isNotEmpty ? 'ELSA: $title\n$url' : 'ELSA: $title',
                            ));
                          },
                        ),
                      ),
                      if (url.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: _ActionButton(
                            icon: Icons.calendar_month_rounded,
                            label: 'Kalender',
                            color: _color,
                            onTap: _addToCalendar,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _ActionButton(
                            icon: Icons.alarm_rounded,
                            label: 'Erinnern',
                            color: _color,
                            onTap: _showReminderSheet,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (url.isNotEmpty) ...[
                    const SizedBox(height: 32),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        decoration: BoxDecoration(
                          color: _isRegistered ? Colors.green.shade500 : _color,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: _isRegistered
                                ? null
                                : () async {
                                    final confirmed = await widget.onRegister();
                                    if (confirmed && mounted) {
                                      setState(() => _isRegistered = true);
                                    }
                                  },
                            child: Center(
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: _isRegistered
                                    ? [
                                        const Icon(Icons.check_rounded, color: Colors.white, size: 20),
                                        const SizedBox(width: 8),
                                        const Text('Angemeldet',
                                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                                      ]
                                    : [
                                        const Text('Jetzt anmelden',
                                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                                        const SizedBox(width: 8),
                                        const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18),
                                      ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(label,
                style: TextStyle(
                    fontSize: 12,
                    color: color,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// BOOKMARKS PAGE – Lesezeichenverzeichnis
// ============================================================

class BookmarksPage extends StatefulWidget {
  final List<Map<String, String>> bookmarkedEvents;
  final void Function(Map<String, String> event) onToggleBookmark;
  final Future<bool> Function(Map<String, String> event) onRegister;
  final Set<String> registeredUrls;

  const BookmarksPage({
    super.key,
    required this.bookmarkedEvents,
    required this.onToggleBookmark,
    required this.onRegister,
    required this.registeredUrls,
  });

  @override
  State<BookmarksPage> createState() => _BookmarksPageState();
}

class _BookmarksPageState extends State<BookmarksPage> {
  static const Map<String, Color> _categoryColors = {
    'Moot Court': Color(0xFF6C3CE1),
    'Praktikum': Color(0xFF0055B8),
    'Meet & Greet': Color(0xFF00A896),
    'Artikel': Color(0xFF1976D2),
  };

  static const Map<String, IconData> _categoryIcons = {
    'Moot Court': Icons.gavel_rounded,
    'Praktikum': Icons.work_outline_rounded,
    'Meet & Greet': Icons.people_outline_rounded,
    'Artikel': Icons.article_outlined,
  };

  late List<Map<String, String>> _events;

  @override
  void initState() {
    super.initState();
    _events = List.from(widget.bookmarkedEvents);
  }

  void _remove(Map<String, String> event) {
    setState(() => _events.removeWhere((e) => e['url'] == event['url']));
    widget.onToggleBookmark(event);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 160,
            pinned: true,
            backgroundColor: const Color(0xFF4A1FBF),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_rounded, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
            title: const Text('Lesezeichen',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.pin,
              background: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF2A0E7A), Color(0xFF4A1FBF), Color(0xFF7C4DFF)],
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.bookmarks_rounded,
                              color: Colors.white, size: 26),
                        ),
                        const SizedBox(height: 10),
                        const Text('Meine Lesezeichen',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 2),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          child: Text(
                            _events.isEmpty
                                ? 'Noch nichts gespeichert'
                                : '${_events.length} Event${_events.length == 1 ? '' : 's'} gespeichert',
                            key: ValueKey(_events.length),
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_events.isEmpty)
            SliverFillRemaining(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.bookmark_border_rounded,
                        size: 72, color: Colors.grey.shade200),
                    const SizedBox(height: 18),
                    Text('Noch keine Lesezeichen',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey.shade500)),
                    const SizedBox(height: 8),
                    Text(
                      'Tippe auf das  bei einem Event,\num es hier zu speichern.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 60),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (_, i) => _buildCard(_events[i]),
                  childCount: _events.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCard(Map<String, String> event) {
    final category = event['category']!;
    final url = event['url']!;
    final color = _categoryColors[category] ?? kPrimaryBlue;
    final icon = _categoryIcons[category] ?? Icons.event_rounded;
    final isRegistered = widget.registeredUrls.contains(url);

    return Dismissible(
      key: ValueKey(url),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: Colors.red.shade400,
          borderRadius: BorderRadius.circular(22),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.bookmark_remove_rounded, color: Colors.white, size: 28),
            SizedBox(height: 4),
            Text('Entfernen',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold)),
          ],
        ),
      ),
      onDismissed: (_) => _remove(event),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white, Color(0xFFF4F8FF)],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: color.withValues(alpha: 0.14),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
                color: color.withValues(alpha: 0.13),
                blurRadius: 28,
                offset: const Offset(0, 10)),
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 3)),
            BoxShadow(
                color: Colors.white.withValues(alpha: 0.75),
                blurRadius: 1,
                offset: const Offset(-1, -1)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Column(
            children: [
              Container(
                height: 4,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      colors: [color, color.withValues(alpha: 0.45)]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(icon, color: color, size: 18),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(category,
                              style: TextStyle(
                                  color: color,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold)),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: () => _remove(event),
                          child: Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(Icons.bookmark_remove_rounded,
                                color: Colors.red.shade400, size: 20),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(event['title']!,
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: kTextPrimary,
                            height: 1.35)),
                    const SizedBox(height: 14),
                    Row(children: [
                      const Icon(Icons.location_on_outlined,
                          size: 14, color: kTextSecondary),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(event['location']!,
                            style: const TextStyle(
                                fontSize: 13, color: kTextSecondary),
                            overflow: TextOverflow.ellipsis),
                      ),
                    ]),
                    const SizedBox(height: 5),
                    Row(children: [
                      const Icon(Icons.calendar_today_outlined,
                          size: 14, color: kTextSecondary),
                      const SizedBox(width: 4),
                      Text(event['date']!,
                          style: const TextStyle(
                              fontSize: 13, color: kTextSecondary)),
                    ]),
                    if (url.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: isRegistered
                                  ? [Colors.green.shade500, Colors.green.shade600]
                                  : [color, color.withValues(alpha: 0.78)],
                            ),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                              width: 1.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: (isRegistered ? Colors.green : color)
                                    .withValues(alpha: 0.35),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(13),
                              onTap: isRegistered
                                  ? null
                                  : () => widget.onRegister(event),
                              child: Center(
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: isRegistered
                                      ? [
                                          const Icon(Icons.check_rounded,
                                              color: Colors.white, size: 18),
                                          const SizedBox(width: 8),
                                          const Text('Angemeldet',
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14)),
                                        ]
                                      : [
                                          const Text('Jetzt anmelden',
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14)),
                                          const SizedBox(width: 6),
                                          const Icon(Icons.arrow_forward_rounded,
                                              color: Colors.white, size: 16),
                                        ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// NEWS TAB
// ============================================================

class _NewsTab extends StatefulWidget {
  const _NewsTab();
  @override
  State<_NewsTab> createState() => _NewsTabState();
}

class _NewsTabState extends State<_NewsTab> {
  List<Article> _articles = [];
  bool _isLoading = true;
  final TextEditingController _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final snap = await FirebaseFirestore.instance.collection('articles').get();
      setState(() {
        _articles = snap.docs.map(Article.fromFirestore).toList();
        _isLoading = false;
      });
    } catch (_) {
      setState(() => _isLoading = false);
    }
  }

  List<Article> get _filtered {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _articles;
    return _articles
        .where((a) =>
            a.title.toLowerCase().contains(q) ||
            (a.summary ?? '').toLowerCase().contains(q) ||
            (a.author ?? '').toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = _filtered;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: kPrimaryBlue,
        title: const Text('News',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          ValueListenableBuilder<ThemeMode>(
            valueListenable: themeNotifier,
            builder: (_, mode, __) => IconButton(
              icon: Icon(
                mode == ThemeMode.dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                color: Colors.white,
              ),
              onPressed: () {
                themeNotifier.value = mode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
              },
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  hintText: 'Artikel suchen...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF1E2128) : Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                      ? Center(child: Text('Keine Artikel gefunden.',
                          style: TextStyle(color: Colors.grey.shade500)))
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          itemCount: items.length,
                          itemBuilder: (_, i) => _ArticleCard(article: items[i], isDark: isDark),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArticleCard extends StatelessWidget {
  final Article article;
  final bool isDark;
  const _ArticleCard({required this.article, required this.isDark});

  String _monthName(int m) {
    const months = ['Jan','Feb','Mär','Apr','Mai','Jun','Jul','Aug','Sep','Okt','Nov','Dez'];
    return months[m - 1];
  }

  @override
  Widget build(BuildContext context) {
    final isEvent = article.type == 'event';
    final color = isEvent ? const Color(0xFF00A896) : kPrimaryBlue;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E2128) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
              child: Icon(isEvent ? Icons.event_rounded : Icons.article_rounded, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(article.title,
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15,
                          color: isDark ? Colors.white : kTextPrimary),
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  if ((article.summary ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(article.summary!,
                        style: TextStyle(fontSize: 13, color: isDark ? Colors.white60 : kTextSecondary),
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if ((article.author ?? '').isNotEmpty)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.person_outline_rounded, size: 12, color: isDark ? Colors.white54 : kTextSecondary),
                          const SizedBox(width: 3),
                          Text(article.author!, style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : kTextSecondary)),
                        ]),
                      ...article.tags.take(2).map((tag) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                            child: Text(tag, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
                          )),
                      if (article.date != null)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.calendar_today_outlined, size: 12, color: isDark ? Colors.white38 : kTextSecondary),
                          const SizedBox(width: 3),
                          Text('${article.date!.day}. ${_monthName(article.date!.month)} ${article.date!.year}',
                              style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : kTextSecondary)),
                        ]),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// BOOKMARKS TAB
// ============================================================

class _BookmarksTab extends StatefulWidget {
  const _BookmarksTab();
  @override
  State<_BookmarksTab> createState() => _BookmarksTabState();
}

class _BookmarksTabState extends State<_BookmarksTab> {
  List<Map<String, String>> _bookmarks = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('bookmarked_events');
    if (raw != null && mounted) {
      final decoded = jsonDecode(raw) as List;
      setState(() {
        _bookmarks = decoded.map<Map<String, String>>((e) => Map<String, String>.from(e as Map)).toList();
      });
    }
  }

  Future<void> _remove(Map<String, String> event) async {
    setState(() => _bookmarks.removeWhere((e) => e['title'] == event['title']));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('bookmarked_events', jsonEncode(_bookmarks));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: const Color(0xFF4A1FBF),
        title: const Text('Lesezeichen', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: _bookmarks.isEmpty
          ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.bookmarks_outlined, size: 64, color: Colors.grey.shade400),
              const SizedBox(height: 16),
              Text('Noch keine Lesezeichen.', style: TextStyle(color: Colors.grey.shade500, fontSize: 15)),
            ]))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _bookmarks.length,
                itemBuilder: (_, i) {
                  final event = _bookmarks[i];
                  const colors = {
                    'Moot Court': Color(0xFF6C3CE1),
                    'Praktikum': Color(0xFF0055B8),
                    'Meet & Greet': Color(0xFF00A896),
                    'Artikel': Color(0xFF1976D2),
                  };
                  final color = colors[event['category']] ?? kPrimaryBlue;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E2128) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05), blurRadius: 8, offset: const Offset(0, 2))],
                    ),
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                        child: Icon(Icons.event_rounded, color: color, size: 22),
                      ),
                      title: Text(event['title'] ?? '', style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : kTextPrimary)),
                      subtitle: (event['location'] ?? '').isNotEmpty
                          ? Text(event['location']!, style: TextStyle(color: isDark ? Colors.white60 : kTextSecondary))
                          : null,
                      trailing: IconButton(
                        icon: const Icon(Icons.bookmark_remove_rounded, color: Colors.redAccent),
                        onPressed: () => _remove(event),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

// ============================================================
// SETTINGS TAB
// ============================================================

class _SettingsTab extends StatefulWidget {
  const _SettingsTab();
  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  bool _pushActive = true;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => setState(() => _pushActive = p.getBool('push_active') ?? true));
  }

  Future<void> _setPush(bool val) async {
    setState(() => _pushActive = val);
    final p = await SharedPreferences.getInstance();
    await p.setBool('push_active', val);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: kPrimaryBlue,
        title: const Text('Einstellungen', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _SectionCard(title: 'Darstellung', isDark: isDark, children: [
            ValueListenableBuilder<ThemeMode>(
              valueListenable: themeNotifier,
              builder: (_, mode, __) => _TileItem(
                icon: mode == ThemeMode.dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                label: 'Dark Mode',
                isDark: isDark,
                trailing: Switch(
                  value: mode == ThemeMode.dark,
                  activeThumbColor: kPrimaryBlue,
                  onChanged: (v) => themeNotifier.value = v ? ThemeMode.dark : ThemeMode.light,
                ),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          _SectionCard(title: 'Benachrichtigungen', isDark: isDark, children: [
            _TileItem(
              icon: Icons.notifications_rounded,
              label: 'Push-Benachrichtigungen',
              isDark: isDark,
              trailing: Switch(value: _pushActive, activeThumbColor: kPrimaryBlue, onChanged: _setPush),
            ),
          ]),
          const SizedBox(height: 16),
          _SectionCard(title: 'Fotoalbum', isDark: isDark, children: [
            _TileItem(
              icon: Icons.photo_library_rounded,
              label: 'Fotoalbum öffnen',
              isDark: isDark,
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Colors.grey),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AlbumPage())),
            ),
          ]),
          const SizedBox(height: 16),
          _SectionCard(title: 'Admin', isDark: isDark, children: [
            _TileItem(
              icon: Icons.admin_panel_settings_rounded,
              label: 'Admin-Bereich',
              isDark: isDark,
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Colors.grey),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminLoginScreen())),
            ),
          ]),
          const SizedBox(height: 32),
          Center(child: Text('ELSA Vienna App', style: TextStyle(color: isDark ? Colors.white38 : Colors.grey.shade400, fontSize: 12))),
          const SizedBox(height: 4),
          Center(child: Text('coded by Ardelan Özyurt & Niko Korez', style: TextStyle(color: isDark ? Colors.white24 : Colors.grey.shade300, fontSize: 11))),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final bool isDark;
  final List<Widget> children;
  const _SectionCard({required this.title, required this.isDark, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(title.toUpperCase(),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white54 : kTextSecondary, letterSpacing: 1.2)),
        ),
        Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E2128) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05), blurRadius: 6, offset: const Offset(0, 2))],
          ),
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _TileItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDark;
  final Widget trailing;
  final VoidCallback? onTap;
  const _TileItem({required this.icon, required this.label, required this.isDark, required this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: kPrimaryBlue.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: kPrimaryBlue, size: 20),
      ),
      title: Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500,
          color: isDark ? Colors.white : kTextPrimary)),
      trailing: trailing,
    );
  }
}

// ============================================================
// ALBUM PAGE
// ============================================================

class AlbumPage extends StatefulWidget {
  const AlbumPage({super.key});

  @override
  State<AlbumPage> createState() => _AlbumPageState();
}

class _AlbumPageState extends State<AlbumPage> {
  List<AlbumItem> _items = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAlbum();
  }

  Future<void> _loadAlbum() async {
    setState(() => _isLoading = true);
    try {
      final snap = await FirebaseFirestore.instance
          .collection('album')
          .orderBy('date', descending: true)
          .get();
      setState(() {
        _items = snap.docs.map(AlbumItem.fromFirestore).toList();
        _isLoading = false;
      });
    } catch (_) {
      try {
        final snap = await FirebaseFirestore.instance.collection('album').get();
        setState(() {
          _items = snap.docs.map(AlbumItem.fromFirestore).toList();
          _isLoading = false;
        });
      } catch (e) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _openPhoto(int index) {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => _PhotoViewPage(items: _items, initialIndex: index),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: kPrimaryBlue,
        title: const Text('Fotoalbum',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.photo_library_outlined,
                          size: 64, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      Text('Noch keine Fotos vorhanden.',
                          style: TextStyle(color: Colors.grey.shade500, fontSize: 15)),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadAlbum,
                  child: GridView.builder(
                    padding: const EdgeInsets.all(4),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 3,
                      mainAxisSpacing: 3,
                    ),
                    itemCount: _items.length,
                    itemBuilder: (ctx, i) {
                      final item = _items[i];
                      return GestureDetector(
                        onTap: () => _openPhoto(i),
                        child: Hero(
                          tag: 'album_${item.id}',
                          child: Image.network(
                            item.imageURL,
                            fit: BoxFit.cover,
                            loadingBuilder: (_, child, progress) => progress == null
                                ? child
                                : Container(
                                    color: Colors.grey.shade200,
                                    child: const Center(
                                        child: CircularProgressIndicator(strokeWidth: 2)),
                                  ),
                            errorBuilder: (_, __, ___) => Container(
                              color: Colors.grey.shade200,
                              child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

// ============================================================
// FOTO VOLLBILD ANSICHT
// ============================================================

class _PhotoViewPage extends StatefulWidget {
  final List<AlbumItem> items;
  final int initialIndex;

  const _PhotoViewPage({required this.items, required this.initialIndex});

  @override
  State<_PhotoViewPage> createState() => _PhotoViewPageState();
}

class _PhotoViewPageState extends State<_PhotoViewPage> {
  late PageController _ctrl;
  late int _current;

  @override
  void initState() {
    super.initState();
    _current = widget.initialIndex;
    _ctrl = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.items[_current];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text('${_current + 1} / ${widget.items.length}',
            style: const TextStyle(color: Colors.white)),
      ),
      body: Stack(
        children: [
          PageView.builder(
            controller: _ctrl,
            itemCount: widget.items.length,
            onPageChanged: (i) => setState(() => _current = i),
            itemBuilder: (_, i) {
              final it = widget.items[i];
              return Hero(
                tag: 'album_${it.id}',
                child: InteractiveViewer(
                  child: Center(
                    child: Image.network(it.imageURL,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(
                            Icons.broken_image_outlined,
                            color: Colors.white,
                            size: 64)),
                  ),
                ),
              );
            },
          ),
          if (item.caption != null && item.caption!.isNotEmpty)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black.withValues(alpha: 0.75), Colors.transparent],
                  ),
                ),
                child: Text(item.caption!,
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                    textAlign: TextAlign.center),
              ),
            ),
        ],
      ),
    );
  }
}
