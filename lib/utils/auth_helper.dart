import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../telas/tela_login.dart';

Future<void> tratarSessaoExpirada(BuildContext context) async {
  // 1. Limpa o Token JWT do celular
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove('jwt_token');

  // 2. Desloga totalmente do Google e do Firebase
  await GoogleSignIn.instance.signOut();
  await FirebaseAuth.instance.signOut();

  // 3. Avisa o usuário e redireciona apagando o histórico de telas
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Sua sessão expirou. Por favor, faça login novamente.'),
        backgroundColor: Colors.orange,
        duration: Duration(seconds: 4),
      ),
    );

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const TelaLogin()),
      (Route<dynamic> route) => false, // Remove todas as telas anteriores
    );
  }
}
