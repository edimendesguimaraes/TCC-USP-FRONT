import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:tcc_app/telas/tela_admin_ocorrencias.dart';

import '../utils/auth_helper.dart';
import 'tela_nova_ocorrencia.dart';
import 'tela_minhas_ocorrencias.dart';
import 'tela_dashboard_admin.dart';

class TelaPainel extends StatefulWidget {
  const TelaPainel({super.key});

  @override
  State<TelaPainel> createState() => _TelaPainelState();
}

class _TelaPainelState extends State<TelaPainel> {
  int _pontos = 0;
  bool _carregandoPerfil = true;
  bool _isAdmin = false;
  
  int _notificacoesNaoLidas = 0;
  final List<Map<String, String>> _notificacoes = [];

  @override
  void initState() {
    super.initState();
    _buscarPontuacaoReal();
    _configurarOuvinteNotificacoes(); // Liga o radar de notificações!
  }


  void _configurarOuvinteNotificacoes() {
    // 1. Quando chega com o App em primeiro plano (aberto na tela)
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      if (message.notification != null) {
        setState(() {
          // Adiciona a nova mensagem no topo da lista
          _notificacoes.insert(0, {
            'titulo':
                message.notification!.title ?? 'Atualização da Prefeitura',
            'corpo': message.notification!.body ?? '',
          });
          // Aumenta a bolinha vermelha
          _notificacoesNaoLidas++;
        });

        // Mostra um aviso rápido na base da tela
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              message.notification!.title ?? 'Nova notificação recebida!',
            ),
            backgroundColor: Theme.of(context).colorScheme.primary,
            action: SnackBarAction(
              label: 'VER',
              textColor: Colors.white,
              onPressed: _abrirPainelNotificacoes,
            ),
          ),
        );
      }
    });

    // 2. Quando o usuário clica na notificação na barra superior do celular (App em background)
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) async {
      print('Usuário clicou na notificação do Firebase!');

      // LOGA O EVENTO NO ANALYTICS DE QUE ELE ABRIU VIA NOTIFICAÇÃO
      await FirebaseAnalytics.instance.logEvent(
        name: 'abriu_notificacao_prefeitura',
        parameters: {'titulo': message.notification?.title ?? 'Sem título'},
      );

      // Abre direto a gaveta de mensagens pra ele ler
      _abrirPainelNotificacoes();
    });
  }

  // GAVETA DE NOTIFICAÇÕES (Abre de baixo para cima)
  void _abrirPainelNotificacoes() {
    // Quando o usuário abre, zeramos a bolinha vermelha
    setState(() => _notificacoesNaoLidas = 0);

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Suas notificações',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(),
              if (_notificacoes.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32.0),
                  child: Center(
                    child: Text(
                      'Nenhuma novidade por enquanto.',
                      style: TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.builder(
                    itemCount: _notificacoes.length,
                    itemBuilder: (context, index) {
                      final notif = _notificacoes[index];
                      return Card(
                        elevation: 1,
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Colors.blueAccent,
                            child: Icon(
                              Icons.notifications_active,
                              color: Colors.white,
                            ),
                          ),
                          title: Text(
                            notif['titulo']!,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(notif['corpo']!),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _buscarPontuacaoReal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final tokenJwt = prefs.getString('jwt_token');

      if (tokenJwt == null) {
        if (mounted) await tratarSessaoExpirada(context);
        return;
      }
      try {
        final parts = tokenJwt.split('.');
        if (parts.length == 3) {
          final payload = parts[1];
          final normalized = base64Url.normalize(payload);
          final resp = utf8.decode(base64Url.decode(normalized));
          final payloadMap = jsonDecode(resp);

          // Verifica a role/perfil dentro do token
          final role =
              payloadMap['role'] ??
              payloadMap['http://schemas.microsoft.com/ws/2008/06/identity/claims/role'] ??
              '';
          setState(() {
            _isAdmin = (role == 'Admin');
          });
        }
      } catch (e) {
        print('Erro ao ler permissões: $e');
      }

      final baseUrl = dotenv.env['API_BASE_URL'];
      final url = Uri.parse('$baseUrl/Usuarios/me');

      final response = await http.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $tokenJwt',
        },
      );

      if (response.statusCode == 200) {
        final dadosUsuario = jsonDecode(response.body);
        setState(() {
          _pontos = dadosUsuario['pontos'] ?? 0;
        });
      } else if (response.statusCode == 401) {
        if (mounted) await tratarSessaoExpirada(context);
      }
    } catch (e) {
      print('Erro ao buscar perfil: $e');
    } finally {
      if (mounted) setState(() => _carregandoPerfil = false);
    }
  }

  List<Widget> _desenharEstrelas() {
    int nivel = _pontos ~/ 50;
    List<Widget> estrelas = [];
    for (int i = 0; i < 5; i++) {
      if (i < nivel) {
        estrelas.add(const Icon(Icons.star, color: Colors.amber, size: 40));
      } else {
        estrelas.add(
          const Icon(Icons.star_border, color: Colors.amber, size: 40),
        );
      }
    }
    return estrelas;
  }

  String _obterTituloNivel() {
    if (_pontos < 50) return 'Cidadão Iniciante';
    if (_pontos < 150) return 'Cidadão Ativo';
    if (_pontos < 250) return 'Zelador do Bairro';
    return 'Herói da Cidade';
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Painel do Cidadão'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          
          IconButton(
            icon: Badge(
              isLabelVisible: _notificacoesNaoLidas > 0,
              label: Text('$_notificacoesNaoLidas'),
              child: const Icon(Icons.notifications),
            ),
            onPressed: _abrirPainelNotificacoes,
          ),
          
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await GoogleSignIn.instance.signOut();
              await FirebaseAuth.instance.signOut();
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: Colors.blue.shade100,
                  backgroundImage: user?.photoURL != null
                      ? NetworkImage(user!.photoURL!)
                      : null,
                  child: user?.photoURL == null
                      ? const Icon(Icons.person, size: 30, color: Colors.blue)
                      : null,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Olá,',
                        style: TextStyle(fontSize: 16, color: Colors.grey),
                      ),
                      Text(
                        user?.displayName ?? 'Cidadão',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 30),

            Card(
              elevation: 4,
              color: Colors.blue.shade50,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: _carregandoPerfil
                    ? const Center(child: CircularProgressIndicator())
                    : Column(
                        children: [
                          const Text(
                            'Seu nível de engajamento',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: _desenharEstrelas(),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '$_pontos Pontos • ${_obterTituloNivel()}',
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.blue.shade800,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Text(
                            'Continue reportando para subir de nível!',
                            style: TextStyle(fontSize: 14, color: Colors.grey),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 30),

            const Text(
              'Ações',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),

            ElevatedButton.icon(
              icon: const Icon(Icons.add_a_photo, size: 30),
              label: const Text(
                'Reportar novo problema',
                style: TextStyle(fontSize: 18),
              ),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.all(20),
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
                alignment: Alignment.centerLeft,
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const TelaNovaOcorrencia(),
                  ),
                ).then((_) => _buscarPontuacaoReal());
              },
            ),
            const SizedBox(height: 16),

            ElevatedButton.icon(
              icon: const Icon(Icons.format_list_bulleted, size: 30),
              label: const Text(
                'Minhas ocorrências',
                style: TextStyle(fontSize: 18),
              ),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.all(20),
                backgroundColor: Colors.grey.shade200,
                foregroundColor: Colors.black87,
                alignment: Alignment.centerLeft,
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const TelaMinhasOcorrencias(),
                  ),
                );
              },
            ),
            if (_isAdmin) ...[
              const SizedBox(height: 30),
              const Divider(thickness: 2),
              const SizedBox(height: 10),

              const Text(
                'Gestão Municipal (Admin)',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.redAccent,
                ),
              ),
              const SizedBox(height: 16),

              // NOVO BOTÃO: DASHBOARD
              ElevatedButton.icon(
                icon: const Icon(Icons.pie_chart, size: 30),
                label: const Text(
                  'Dashboard Analítico',
                  style: TextStyle(fontSize: 18),
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.all(20),
                  backgroundColor:
                      Colors.indigo, // Cor diferenciada para estatísticas
                  foregroundColor: Colors.white,
                  alignment: Alignment.centerLeft,
                ),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const TelaDashboardAdmin(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),

              // BOTÃO ANTIGO: CAIXA DE ENTRADA
              ElevatedButton.icon(
                icon: const Icon(Icons.admin_panel_settings, size: 30),
                label: const Text(
                  'Minhas ocorrências',
                  style: TextStyle(fontSize: 18),
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.all(20),
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Colors.white,
                  alignment: Alignment.centerLeft,
                ),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const TelaAdminOcorrencias(),
                    ),
                  ).then((_) => _buscarPontuacaoReal());
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
