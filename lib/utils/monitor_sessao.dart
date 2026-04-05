import 'dart:async';
import 'package:flutter/material.dart';
import 'package:jwt_decoder/jwt_decoder.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../main.dart';
import '../telas/tela_login.dart';

class MonitorSessao {
  static Timer? _timerExpiracao;

  static void iniciarMonitoramento(String tokenJwt) {
    // 1. Cancela qualquer timer antigo que tenha ficado preso
    _timerExpiracao?.cancel();

    // 2. Descobre que horas o token morre
    DateTime dataExpiracao = JwtDecoder.getExpirationDate(tokenJwt);
    Duration tempoRestante = dataExpiracao.difference(DateTime.now());

    print('⏳ Sessão expira em: ${tempoRestante.inMinutes} minutos');

    // 3. Se o token já estiver vencido, derruba na hora
    if (tempoRestante.isNegative) {
      _encerrarSessao();
    } else {
      // 4. Arma o relógio para disparar exatamente quando o tempo acabar
      _timerExpiracao = Timer(tempoRestante, _encerrarSessao);
    }
  }

  static void cancelarMonitoramento() {
    _timerExpiracao?.cancel();
  }

  static Future<void> _encerrarSessao() async {
    print('🔴 Sessão expirada! Deslogando o usuário...');

    // Limpa os dados
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('jwt_token');
    await FirebaseAuth.instance.signOut();

    await GoogleSignIn.instance.signOut();

    // Mostra um aviso para o usuário
    final context = navigatorKey.currentContext;
    if (context != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sua sessão expirou por segurança. Por favor, faça login novamente.',
          ),
          backgroundColor: Colors.orange,
          duration: Duration(seconds: 4),
        ),
      );

      // Joga o usuário para a Tela de Login, destruindo o histórico de telas
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const TelaLogin()),
        (route) => false,
      );
    }
  }
}
