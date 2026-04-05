import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:intl/intl.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geocoding/geocoding.dart';
import '../utils/auth_helper.dart';

class TelaAdminOcorrencias extends StatefulWidget {
  const TelaAdminOcorrencias({super.key});

  @override
  State<TelaAdminOcorrencias> createState() => _TelaAdminOcorrenciasState();
}

class _TelaAdminOcorrenciasState extends State<TelaAdminOcorrencias> {
  List<dynamic> _ocorrencias = [];
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _buscarTodasOcorrencias();
  }

  Future<void> _buscarTodasOcorrencias() async {
    setState(() => _carregando = true);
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

        setState(() {
          // Oculta apenas as canceladas (5) para a prefeitura focar no que importa
          _ocorrencias = dados.where((o) => o['status'] != 5).toList();
        });
      } else if (response.statusCode == 403) {
        _mostrarSnack(
          'Acesso negado. Não tem permissão de administrador.',
          isErro: true,
        );
      } else if (response.statusCode == 401) {
        if (mounted) await tratarSessaoExpirada(context);
      }
    } catch (e) {
      _mostrarSnack('Erro ao ligar ao servidor.', isErro: true);
    } finally {
      setState(() => _carregando = false);
    }
  }

  String _traduzirStatus(int status) {
    switch (status) {
      case 1:
        return 'Aberta';
      case 2:
        return 'Em análise';
      case 3:
        return 'Em andamento';
      case 4:
        return 'Resolvida';
      case 5:
        return 'Cancelada';
      default:
        return 'Desconhecido';
    }
  }

  Color _corStatus(int status) {
    switch (status) {
      case 1:
        return Colors.blue.shade600;
      case 2:
        return Colors.orange.shade600;
      case 3:
        return Colors.purple.shade500;
      case 4:
        return Colors.green.shade600;
      default:
        return Colors.grey.shade600;
    }
  }

  // GAVETA PARA ATUALIZAR STATUS E RESPONDER
  void _abrirPainelEdicao(Map<String, dynamic> ocorrencia) {
    int novoStatus = ocorrencia['status'];
    final respostaController = TextEditingController(
      text: ocorrencia['respostaPrefeitura'] ?? '',
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setStateSheet) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 24,
                right: 24,
                top: 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.edit_document,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'Gerenciar Solicitação',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  DropdownButtonFormField<int>(
                    decoration: InputDecoration(
                      labelText: 'Status do Problema',
                      filled: true,
                      fillColor: Colors.grey.shade100,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    value: novoStatus,
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('Aberta')),
                      DropdownMenuItem(value: 2, child: Text('Em Análise')),
                      DropdownMenuItem(value: 3, child: Text('Em Andamento')),
                      DropdownMenuItem(value: 4, child: Text('Resolvida')),
                      DropdownMenuItem(value: 5, child: Text('Cancelada')),
                    ],
                    onChanged: (val) => setStateSheet(() => novoStatus = val!),
                  ),
                  const SizedBox(height: 16),

                  TextField(
                    controller: respostaController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Resposta Oficial ao Cidadão',
                      hintText: 'Ex: A equipe já foi enviada ao local...',
                      filled: true,
                      fillColor: Colors.grey.shade100,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _atualizarOcorrencia(
                        ocorrencia['id'],
                        novoStatus,
                        respostaController.text,
                      );
                    },
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text(
                      'SALVAR E NOTIFICAR CIDADÃO',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _atualizarOcorrencia(
    String id,
    int novoStatus,
    String resposta,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final tokenJwt = prefs.getString('jwt_token');

      final baseUrl = dotenv.env['API_BASE_URL'] ?? '';
      final url = Uri.parse(
        '$baseUrl/Ocorrencias/$id/status'.replaceAll(
          '//Ocorrencias',
          '/Ocorrencias',
        ),
      );

      final response = await http.patch(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $tokenJwt',
        },
        body: jsonEncode({
          'novoStatus': novoStatus,
          'respostaPrefeitura': resposta.isEmpty ? null : resposta,
        }),
      );

      if (response.statusCode == 204 || response.statusCode == 200) {
        _mostrarSnack(
          'Atualizado com sucesso! Cidadão notificado!',
          isErro: false,
        );
        _buscarTodasOcorrencias();
      } else {
        _mostrarSnack('Falha ao atualizar o status.', isErro: true);
      }
    } catch (e) {
      _mostrarSnack('Erro de comunicação com o servidor.', isErro: true);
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
            final mapHeight = screenHeight * 0.70 - 80;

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

  void _mostrarSnack(String msg, {required bool isErro}) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: isErro ? Colors.red : Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text(
          'Caixa de Entrada - Prefeitura',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _ocorrencias.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.done_all, size: 80, color: Colors.grey.shade300),
                  const SizedBox(height: 16),
                  Text(
                    'Nenhuma solicitação pendente!',
                    style: TextStyle(fontSize: 18, color: Colors.grey.shade600),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _ocorrencias.length,
              itemBuilder: (context, index) {
                final o = _ocorrencias[index];
                final dataFormatada = DateFormat(
                  'dd/MM/yyyy • HH:mm',
                ).format(DateTime.parse(o['dataCriacao']).toLocal());

                return Card(
                  elevation: 2,
                  margin: const EdgeInsets.only(bottom: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _abrirPainelEdicao(o),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  o['titulo'],
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18,
                                    color: Colors.black87,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              // CHIP DE STATUS COLORIDO
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _corStatus(
                                    o['status'],
                                  ).withOpacity(0.1),
                                  border: Border.all(
                                    color: _corStatus(o['status']),
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _traduzirStatus(o['status']).toUpperCase(),
                                  style: TextStyle(
                                    color: _corStatus(o['status']),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            o['descricao'] ?? 'Sem descrição detalhada.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.grey.shade700,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 8),

                          Text(
                            'Reportado por: ${(o['nomeCidadao'] == null || o['nomeCidadao'].toString().trim().isEmpty) ? 'Anônimo' : o['nomeCidadao']}',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade600,
                              fontStyle: FontStyle.italic,
                              fontWeight: FontWeight.w500,
                            ),
                          ),

                          // ===================================
                          const SizedBox(height: 16),
                          Divider(color: Colors.grey.shade200),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.access_time,
                                    size: 14,
                                    color: Colors.grey.shade500,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    dataFormatada,
                                    style: TextStyle(
                                      color: Colors.grey.shade500,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  if (o['fotoUrl'] != null &&
                                      o['fotoUrl'].toString().isNotEmpty)
                                    Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(20),
                                        onTap: () {
                                          _mostrarImagem(o);
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.grey.shade100,
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.image_outlined,
                                                size: 16,
                                                color: Colors.grey.shade700,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                'Locali..',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey.shade700,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Gerenciar',
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.arrow_forward_ios,
                                    size: 14,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
