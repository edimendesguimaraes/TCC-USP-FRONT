import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'package:tcc_app/utils/monitor_sessao.dart';
import 'tela_painel.dart';

class TelaLogin extends StatefulWidget {
  const TelaLogin({super.key});

  @override
  State<TelaLogin> createState() => _TelaLoginState();
}

class _TelaLoginState extends State<TelaLogin> {
  final _emailController = TextEditingController();
  final _senhaController = TextEditingController();
  bool _carregando = false;

  
  Future<bool> _autenticarNoBackendSeguro(User user) async {
    try {
      
      final String? tokenSeguroFirebase = await user.getIdToken();

      if (tokenSeguroFirebase == null) {
        print('Erro: Não foi possível gerar o token do Firebase.');
        return false;
      }
      
      final String baseUrl = dotenv.env['API_BASE_URL'] ?? '';
      final String urlLimpa = '$baseUrl/Auth/login'.replaceAll(
        '//Auth',
        '/Auth',
      );
      final url = Uri.parse(urlLimpa);
      
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json; charset=UTF-8'},
        body: jsonEncode({'TokenFirebase': tokenSeguroFirebase}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final tokenJwt = data['token'];
        print('jwt: ${tokenJwt}');

        // Salva o JWT e liga a segurança
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('jwt_token', tokenJwt);
        MonitorSessao.iniciarMonitoramento(tokenJwt);

        // Cadastra o aparelho para receber os Push Notifications
        await _enviarTokenFcmParaServidor(tokenJwt);

        return true;
      } else {
        print('Erro na API .NET: ${response.statusCode} - ${response.body}');
        return false;
      }
    } catch (e) {
      print('Erro ao conectar com o backend: $e');
      return false;
    }
  }
  
  Future<void> _entrar() async {
    setState(() => _carregando = true);
    try {
      final credencial = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _senhaController.text.trim(),
      );

      if (credencial.user != null) {
        bool sucessoApi = await _autenticarNoBackendSeguro(credencial.user!);
        if (sucessoApi && mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const TelaPainel()),
          );
        } else {
          _mostrarErro('Acesso negado ou falha no servidor.');
        }
      }
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found' || e.code == 'invalid-credential') {
        try {
          final novaCredencial = await FirebaseAuth.instance
              .createUserWithEmailAndPassword(
                email: _emailController.text.trim(),
                password: _senhaController.text.trim(),
              );

          if (novaCredencial.user != null) {
            bool sucessoApi = await _autenticarNoBackendSeguro(
              novaCredencial.user!,
            );
            if (sucessoApi && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Conta criada com sucesso!'),
                  backgroundColor: Colors.green,
                ),
              );
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => const TelaPainel()),
              );
            }
          }
        } catch (e2) {
          _mostrarErro('Erro ao criar conta: $e2');
        }
      } else {
        _mostrarErro('Erro de autenticação: ${e.message}');
      }
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _entrarComGoogle() async {
    setState(() => _carregando = true);
    try {
      final GoogleSignIn googleSignIn = GoogleSignIn.instance;
      await googleSignIn.initialize();
      final GoogleSignInAccount? googleUser = await googleSignIn.authenticate();

      if (googleUser == null) {
        setState(() => _carregando = false);
        return;
      }

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      final credencialFirebase = await FirebaseAuth.instance
          .signInWithCredential(credential);

      if (credencialFirebase.user != null) {
        bool sucessoApi = await _autenticarNoBackendSeguro(
          credencialFirebase.user!,
        );

        if (sucessoApi && mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const TelaPainel()),
          );
        } else {
          _mostrarErro('Acesso negado ou falha no servidor.');
        }
      }
    } catch (e) {
      print('Erro no login com Google: $e');
      _mostrarErro('Falha ao conectar com o Google.');
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  void _mostrarErro(String mensagem) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mensagem), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.location_city,
                  size: 100,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 24),
                const Text(
                  'Zeladoria Cidadã',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Acesse para cuidar do seu bairro',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 48),

                TextField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: 'E-mail',
                    prefixIcon: const Icon(Icons.email_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _senhaController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Senha',
                    prefixIcon: const Icon(Icons.lock_outline),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                _carregando
                    ? const Center(child: CircularProgressIndicator())
                    : ElevatedButton(
                        onPressed: _entrar,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.primary,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text(
                          'Entrar',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                const SizedBox(height: 24),

                Row(
                  children: [
                    Expanded(
                      child: Divider(color: Colors.grey.shade300, thickness: 1),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'OU',
                        style: TextStyle(
                          color: Colors.grey.shade500,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Divider(color: Colors.grey.shade300, thickness: 1),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                OutlinedButton.icon(
                  onPressed: _carregando ? null : _entrarComGoogle,
                  icon: Image.network(
                    'https://developers.google.com/identity/images/g-logo.png',
                    height: 24,
                    width:
                        24, // <-- CORREÇÃO 1: Largura travada evita o erro intermitente
                    errorBuilder: (context, error, stackTrace) {
                      // Se falhar o download da logo, mostra um ícone nativo
                      return const Icon(
                        Icons.g_mobiledata,
                        size: 24,
                        color: Colors.blue,
                      );
                    },
                  ),
                  label: FittedBox(
                    // <-- CORREÇÃO 2: Evita estourar o limite em telas pequenas
                    fit: BoxFit.scaleDown,
                    child: const Text(
                      'Continuar com o Google',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.black87,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _enviarTokenFcmParaServidor(String tokenJwt) async {
    try {
      String? fcmToken = await FirebaseMessaging.instance.getToken();

      if (fcmToken == null) {
        print('⚠️ Não foi possível obter o Token FCM deste aparelho.');
        return;
      }

      print('🚀 Enviando Token FCM para a API: $fcmToken');

      final String baseUrl = dotenv.env['API_BASE_URL'] ?? '';
      final String urlLimpa = '$baseUrl/Usuarios/fcm-token'.replaceAll(
        '//Usuarios',
        '/Usuarios',
      );
      final url = Uri.parse(urlLimpa);

      final response = await http.patch(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $tokenJwt',
        },
        body: jsonEncode({'fcmToken': fcmToken}),
      );

      if (response.statusCode == 200) {
        print('✅ Token FCM atualizado no servidor com sucesso!');
      } else {
        print('❌ Falha ao atualizar Token: ${response.statusCode}');
      }
    } catch (e) {
      print('❌ Erro de conexão ao enviar o FCM Token: $e');
    }
  }
}
