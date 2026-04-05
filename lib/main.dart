import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'telas/tela_login.dart';
import 'telas/tela_painel.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  print("Mensagem recebida em background: ${message.messageId}");
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: ".env");

  // 1. Inicializa o Firebase
  await Firebase.initializeApp();

  // 2. Registra o ouvinte de background ANTES do runApp
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
  // 3. DESENHA A TELA PRIMEIRO! Libera o aplicativo para abrir.
  runApp(const MeuAppZeladoria());

  // 4. Pede as permissões e pega o token em segundo plano, sem travar o App.
  _configurarPushNotifications();
}

Future<void> _configurarPushNotifications() async {
  try {
    FirebaseMessaging messaging = FirebaseMessaging.instance;

    // Mostra a janelinha de permissão pro usuário
    NotificationSettings settings = await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    print('Permissão concedida: ${settings.authorizationStatus}');

    // Pega o Token FCM do aparelho para enviar na API e guardar no banco
    String? fcmToken = await messaging.getToken();
    print('====================================');
    print('TOKEN FCM DO APARELHO: $fcmToken');
    print('====================================');

    // Ouve se o token mudar no futuro
    messaging.onTokenRefresh.listen((novoToken) {
      print('Token atualizado: $novoToken');
    });
  } catch (e) {
    print('Erro ao inicializar o Firebase Messaging: $e');
  }
}

class MeuAppZeladoria extends StatelessWidget {
  const MeuAppZeladoria({super.key});
  static FirebaseAnalytics analytics = FirebaseAnalytics.instance;
  static FirebaseAnalyticsObserver observer = FirebaseAnalyticsObserver(
    analytics: analytics,
  );
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Zeladoria Indaiatuba',
      navigatorObservers: <NavigatorObserver>[observer],
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF005CAA)),
        useMaterial3: true,
      ),
      home: const RoteadorTelas(),
    );
  }
}

class RoteadorTelas extends StatefulWidget {
  const RoteadorTelas({super.key});

  @override
  State<RoteadorTelas> createState() => _RoteadorTelasState();
}

class _RoteadorTelasState extends State<RoteadorTelas> {
  bool _carregando = true;
  bool _logado = false;

  @override
  void initState() {
    super.initState();
    _verificarSessaoCompleta();
  }

  Future<void> _verificarSessaoCompleta() async {
    // Verifica se tem as DUAS chaves: a do Google e a da nossa API
    final userFirebase = FirebaseAuth.instance.currentUser;
    final prefs = await SharedPreferences.getInstance();
    final tokenJwt = prefs.getString('jwt_token');

    if (userFirebase != null && tokenJwt != null) {
      setState(() => _logado = true);
    }
    setState(() => _carregando = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return _logado ? const TelaPainel() : const TelaLogin();
  }
}
