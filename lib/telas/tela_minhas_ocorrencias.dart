import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geocoding/geocoding.dart';

import '../utils/auth_helper.dart';

class TelaMinhasOcorrencias extends StatefulWidget {
  const TelaMinhasOcorrencias({super.key});

  @override
  State<TelaMinhasOcorrencias> createState() => _TelaMinhasOcorrenciasState();
}

class _TelaMinhasOcorrenciasState extends State<TelaMinhasOcorrencias> {
  List<dynamic> _ocorrencias = [];
  bool _carregando = true;
  String _erro = '';

  @override
  void initState() {
    super.initState();
    _buscarOcorrencias();
  }

  Future<void> _buscarOcorrencias() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final tokenJwt = prefs.getString('jwt_token');

      // Se não tem token salvo, já expulsa
      if (tokenJwt == null) {
        if (mounted) await tratarSessaoExpirada(context);
        return;
      }

      final baseUrl = dotenv.env['API_BASE_URL'];
      final url = Uri.parse('$baseUrl/Ocorrencias/minhas');

      final response = await http.get(
        url,
        headers: {
          'Content-Type': 'application/json; charset=UTF-8',
          'Authorization': 'Bearer $tokenJwt',
        },
      );

      if (response.statusCode == 200) {
        setState(() {
          _ocorrencias = jsonDecode(response.body);
          _carregando = false;
        });
      }
      // INTERCEPTADOR DE SESSÃO EXPIRADA
      else if (response.statusCode == 401) {
        if (mounted) await tratarSessaoExpirada(context);
      } else {
        throw Exception('Erro ao carregar dados do servidor.');
      }
    } catch (e) {
      setState(() {
        _erro = e.toString();
        _carregando = false;
      });
    }
  }

  // Traduz o Enum StatusOcorrencia (C#) para a interface
  Map<String, dynamic> _mapearStatus(int statusId) {
    switch (statusId) {
      case 1:
        return {
          'texto': 'Aberta',
          'cor': Colors.orange,
          'icone': Icons.info_outline,
        };
      case 2:
        return {
          'texto': 'Em análise',
          'cor': Colors.amber.shade600,
          'icone': Icons.search,
        };
      case 3:
        return {
          'texto': 'Em andamento',
          'cor': Colors.blue,
          'icone': Icons.build,
        };
      case 4:
        return {
          'texto': 'Resolvida',
          'cor': Colors.green,
          'icone': Icons.check_circle,
        };
      case 5:
        return {
          'texto': 'Cancelada',
          'cor': Colors.grey,
          'icone': Icons.cancel,
        };
      default:
        return {
          'texto': 'Desconhecido',
          'cor': Colors.black,
          'icone': Icons.help,
        };
    }
  }

  // Traduz o Enum CategoriaProblema (C#)
  String _mapearCategoria(int categoriaId) {
    switch (categoriaId) {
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

  void _mostrarFotoAmpliada(String url) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    );
                  },
                  errorBuilder: (context, error, stack) => const Center(
                    child: Icon(
                      Icons.broken_image,
                      size: 64,
                      color: Colors.white54,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 40,
              right: 16,
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, color: Colors.white, size: 24),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _mostrarImagem(Map<String, dynamic> ocorrencia) {
    final String url = ocorrencia['fotoUrl'] ?? '';
    final double? lat = (ocorrencia['latitude'] as num?)?.toDouble();
    final double? lng = (ocorrencia['longitude'] as num?)?.toDouble();
    final bool temLocalizacao = lat != null && lng != null;

    showDialog(
      context: context,
      useSafeArea: false,
      builder: (context) {
        String endereco = 'Buscando endereço...';

        return StatefulBuilder(
          builder: (context, setStateDialog) {
            if (temLocalizacao && endereco == 'Buscando endereço...') {
              placemarkFromCoordinates(lat, lng)
                  .then((placemarks) {
                    if (placemarks.isNotEmpty) {
                      final p = placemarks.first;
                      setStateDialog(() {
                        endereco =
                            '${p.thoroughfare ?? "Rua desconhecida"}, ${p.subThoroughfare ?? "S/N"} - ${p.subLocality ?? ""}';
                      });
                    }
                  })
                  .catchError((_) {
                    setStateDialog(() => endereco = 'Endereço indisponível');
                  });
              endereco = 'Carregando...';
            }

            final screenHeight = MediaQuery.of(context).size.height;
            final imageHeight = screenHeight * 0.30;

            return Dialog(
              backgroundColor: Colors.white,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 24,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: SizedBox(
                height: screenHeight * 0.80,
                child: Column(
                  children: [
                    // === FOTO (30%) - toque para ampliar ===
                    GestureDetector(
                      onTap: () => _mostrarFotoAmpliada(url),
                      child: Stack(
                        children: [
                          ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(20),
                            ),
                            child: Image.network(
                              url,
                              width: double.infinity,
                              height: imageHeight,
                              fit: BoxFit.cover,
                              loadingBuilder: (context, child, progress) {
                                if (progress == null) return child;
                                return Container(
                                  height: imageHeight,
                                  color: Colors.grey.shade200,
                                  child: const Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                );
                              },
                              errorBuilder: (context, error, stack) =>
                                  Container(
                                    height: imageHeight,
                                    color: Colors.grey.shade200,
                                    child: const Center(
                                      child: Icon(
                                        Icons.broken_image,
                                        size: 48,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ),
                            ),
                          ),
                          // Botão fechar
                          Positioned(
                            top: 8,
                            right: 8,
                            child: GestureDetector(
                              onTap: () => Navigator.pop(context),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.close,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                          // Ícone de ampliar
                          Positioned(
                            top: 8,
                            left: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.zoom_in,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Ampliar',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // Endereço sobreposto
                          if (temLocalizacao)
                            Positioned(
                              bottom: 0,
                              left: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.75),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on,
                                      color: Colors.white,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        endereco,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          shadows: [
                                            Shadow(
                                              blurRadius: 4,
                                              color: Colors.black54,
                                            ),
                                          ],
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    
                    if (temLocalizacao)
                      Expanded(
                        child: ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(20),
                          ),
                          child: FlutterMap(
                            options: MapOptions(
                              initialCenter: LatLng(lat, lng),
                              initialZoom: 16.0,
                              interactionOptions: const InteractionOptions(
                                flags:
                                    InteractiveFlag.pinchZoom |
                                    InteractiveFlag.drag,
                              ),
                            ),
                            children: [
                              TileLayer(
                                urlTemplate:
                                    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                userAgentPackageName: 'com.example.tcc_app',
                              ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: LatLng(lat, lng),
                                    width: 40,
                                    height: 40,
                                    child: const Icon(
                                      Icons.location_pin,
                                      color: Colors.red,
                                      size: 40,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (!temLocalizacao)
                      Expanded(
                        child: ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(20),
                          ),
                          child: Container(
                            color: Colors.grey.shade100,
                            child: const Center(
                              child: Text(
                                'Localização não disponível',
                                style: TextStyle(color: Colors.grey),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Minhas ocorrências'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      backgroundColor: Colors.grey.shade100,
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _erro.isNotEmpty
          ? Center(
              child: Text(_erro, style: const TextStyle(color: Colors.red)),
            )
          : _ocorrencias.isEmpty
          ? _construirTelaVazia()
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _ocorrencias.length,
              itemBuilder: (context, index) {
                final item = _ocorrencias[index];
                final status = _mapearStatus(item['status']);
                final categoria = _mapearCategoria(item['categoria']);

                // Formatação simples da data
                final dataString = item['dataCriacao'] as String;
                final data = DateTime.parse(dataString);
                final dataFormatada =
                    '${data.day.toString().padLeft(2, '0')}/${data.month.toString().padLeft(2, '0')}/${data.year}';

                return _construirCartaoOcorrencia(
                  item,
                  status,
                  categoria,
                  dataFormatada,
                );
              },
            ),
    );
  }

  Widget _construirTelaVazia() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox, size: 80, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          const Text(
            'Nenhum problema reportado ainda.',
            style: TextStyle(fontSize: 18, color: Colors.grey),
          ),
          const SizedBox(height: 8),
          const Text(
            'Ajude a sua cidade enviando o primeiro!',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _construirCartaoOcorrencia(
    Map<String, dynamic> item,
    Map<String, dynamic> statusInfo,
    String categoria,
    String data,
  ) {
    final bool isResolvida = item['status'] == 4;
    final int pontos = item['pontosDistribuidos'] ?? 10;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // CABEÇALHO DO CARTÃO (Categoria e Data)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  categoria,
                  style: TextStyle(
                    color: Colors.blue.shade800,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                Text(
                  data,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // TÍTULO
            Text(
              item['titulo'],
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),

            // BADGE DE STATUS E PONTOS
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: statusInfo['cor'].withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: statusInfo['cor']),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        statusInfo['icone'],
                        size: 16,
                        color: statusInfo['cor'],
                      ),
                      const SizedBox(width: 6),
                      Text(
                        statusInfo['texto'],
                        style: TextStyle(
                          color: statusInfo['cor'],
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    // Botão Ver Foto
                    if (item['fotoUrl'] != null &&
                        item['fotoUrl'].toString().isNotEmpty)
                      GestureDetector(
                        onTap: () => _mostrarImagem(item),
                        child: const Icon(
                          Icons.location_pin,
                          size: 28,
                          color: Colors.red,
                        ),
                      ),
                    if (item['fotoUrl'] != null &&
                        item['fotoUrl'].toString().isNotEmpty)
                      const SizedBox(width: 8),
                    // Badge de Pontos Conquistados
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade100,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.star,
                            size: 16,
                            color: Colors.orange,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '+$pontos pts',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.orange,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            
            if (isResolvida && item['respostaPrefeitura'] != null) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(),
              ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: const [
                        Icon(Icons.verified, color: Colors.green, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Resposta da Prefeitura',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item['respostaPrefeitura'],
                      style: const TextStyle(
                        color: Colors.black87,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // BOTÃO DE COMPARTILHAMENTO (Fake Door c/ Analytics)
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          // 1. GRAVA O EVENTO SILENCIOSO NO GOOGLE ANALYTICS
                          await FirebaseAnalytics.instance.logEvent(
                            name: 'clicou_compartilhar_conquista',
                            parameters: {
                              'pontos_ganhos': pontos,
                              'categoria': categoria,
                            },
                          );

                          // 2. AVISA O USUÁRIO (Técnica Porta Falsa)
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  '🎉 Em breve! Você poderá postar sua conquista nas Redes Sociais!',
                                ),
                                backgroundColor: Colors.blue,
                                duration: Duration(seconds: 4),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.share, size: 18),
                        label: const Text('Compartilhar Conquista'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.green.shade700,
                          side: BorderSide(color: Colors.green.shade300),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
