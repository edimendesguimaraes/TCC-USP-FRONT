import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/auth_helper.dart';

class TelaDashboardAdmin extends StatefulWidget {
  const TelaDashboardAdmin({super.key});

  @override
  State<TelaDashboardAdmin> createState() => _TelaDashboardAdminState();
}

class _TelaDashboardAdminState extends State<TelaDashboardAdmin> {
  bool _carregando = true;
  int _alertasIAPendentes = 0;
  // Variáveis de Estatísticas
  int _totalOcorrencias = 0;
  int _pendentes = 0;
  int _resolvidas = 0;
  int _canceladas = 0;

  // Contagem por Categoria
  Map<int, int> _contagemCategorias = {
    1: 0, // Buraco na Via
    2: 0, // Iluminação
    3: 0, // Lixo/Entulho
    4: 0, // Sinalização
    5: 0, // Vazamento
    99: 0, // Outros
  };

  @override
  void initState() {
    super.initState();
    _buscarEstatistiscas();
  }

  Future<void> _buscarEstatistiscas() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final tokenJwt = prefs.getString('jwt_token');

      final baseUrl = dotenv.env['API_BASE_URL'] ?? '';
      final url = Uri.parse(
        '$baseUrl/Ocorrencias/todas'.replaceAll(
          '//Ocorrencias',
          '/Ocorrencias',
        ),
      );

      final response = await http.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $tokenJwt',
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> dados = jsonDecode(response.body);
        _processarDados(dados);
      } else if (response.statusCode == 401) {
        if (mounted) await tratarSessaoExpirada(context);
      }

      try {
        final snapshotIA = await FirebaseFirestore.instance
            .collection('logs_ia_rejeitados')
            .where('status_revisao', isEqualTo: 'pendente')
            .get();

        setState(() {
          _alertasIAPendentes = snapshotIA.docs.length;
        });
      } catch (e) {
        print('Erro ao buscar logs de IA no Firestore: $e');
      }
    } catch (e) {
      print('Erro ao carregar dashboard: $e');
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  void _processarDados(List<dynamic> dados) {
    int pendentes = 0;
    int resolvidas = 0;
    int canceladas = 0;
    Map<int, int> categorias = {1: 0, 2: 0, 3: 0, 4: 0, 5: 0, 99: 0};

    for (var o in dados) {
      // Conta os Status
      int status = o['status'];
      if (status == 1 || status == 2 || status == 3) {
        pendentes++;
      } else if (status == 4) {
        resolvidas++;
      } else if (status == 5) {
        canceladas++;
      }

      // Conta as Categorias
      int cat = o['categoria'] ?? 99;
      categorias[cat] = (categorias[cat] ?? 0) + 1;
    }

    setState(() {
      _totalOcorrencias = dados.length;
      _pendentes = pendentes;
      _resolvidas = resolvidas;
      _canceladas = canceladas;
      _contagemCategorias = categorias;
    });
  }

  String _nomeCategoria(int id) {
    switch (id) {
      case 1:
        return 'Buraco na via';
      case 2:
        return 'Iluminação pública';
      case 3:
        return 'Lixo/entulho';
      case 4:
        return 'Sinalização';
      case 5:
        return 'Vazamento de água';
      default:
        return 'Outros';
    }
  }

  Color _corCategoria(int id) {
    switch (id) {
      case 1:
        return Colors.orange;
      case 2:
        return Colors.yellow.shade700;
      case 3:
        return Colors.brown;
      case 4:
        return Colors.redAccent;
      case 5:
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Dashboard Analítico',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // CABEÇALHO RESUMO
                  const Text(
                    'Visão geral do município',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  Row(
                    children: [
                      Expanded(
                        child: _construirCardMetrica(
                          'Total',
                          _totalOcorrencias,
                          Colors.blue.shade700,
                          Icons.stacked_bar_chart,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _construirCardMetrica(
                          'Pendentes',
                          _pendentes,
                          Colors.orange.shade700,
                          Icons.pending_actions,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _construirCardMetrica(
                          'Resolvidos',
                          _resolvidas,
                          Colors.green.shade600,
                          Icons.check_circle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _construirCardMetrica(
                          'Cancelados',
                          _canceladas,
                          Colors.grey.shade600,
                          Icons.cancel,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),
              
                  const Text(
                    'Monitoramento de IA (Machine Learning)',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _construirCardMetrica(
                          'Divergências pendentes',
                          _alertasIAPendentes,
                          Colors.purple.shade600,
                          Icons.smart_toy,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 32),
                  
                  const Text(
                    'Demandas por categoria',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 16),

                  Card(
                    elevation: 3,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        // O parênteses isola a ordenação, e só depois aplicamos o .map() para transformar em Widgets
                        children:
                            (_contagemCategorias.entries
                                    .where((e) => e.value > 0)
                                    .toList()
                                  ..sort((a, b) => b.value.compareTo(a.value)))
                                .map(
                                  (entry) => _construirBarraCategoria(
                                    entry.key,
                                    entry.value,
                                  ),
                                )
                                .toList(),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),
                                    
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.lightbulb,
                          color: Colors.blue.shade700,
                          size: 30,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'A prefeitura já resolveu ${(_totalOcorrencias > 0 ? (_resolvidas / _totalOcorrencias * 100).toStringAsFixed(1) : 0)}% de todos os problemas reportados pelos cidadãos!',
                            style: TextStyle(
                              color: Colors.blue.shade900,
                              fontWeight: FontWeight.w600,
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

  // WIDGET DO CARD DE MÉTRICA
  Widget _construirCardMetrica(
    String titulo,
    int valor,
    Color cor,
    IconData icone,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [cor, cor.withOpacity(0.7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: cor.withOpacity(0.3),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, color: Colors.white70, size: 28),
          const SizedBox(height: 12),
          Text(
            valor.toString(),
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          Text(
            titulo,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  // WIDGET DA BARRA DE CATEGORIA (PROGRESSO)
  Widget _construirBarraCategoria(int idCategoria, int quantidade) {
    double percentual = _totalOcorrencias > 0
        ? quantidade / _totalOcorrencias
        : 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _nomeCategoria(idCategoria),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              Text(
                '$quantidade (${(percentual * 100).toStringAsFixed(0)}%)',
                style: TextStyle(
                  color: Colors.grey.shade700,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: percentual,
              minHeight: 10,
              backgroundColor: Colors.grey.shade200,
              valueColor: AlwaysStoppedAnimation<Color>(
                _corCategoria(idCategoria),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
