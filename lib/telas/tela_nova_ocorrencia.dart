import 'dart:io';
import 'dart:convert';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import '../utils/auth_helper.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:path/path.dart' as path;
import 'package:geocoding/geocoding.dart';

class TelaNovaOcorrencia extends StatefulWidget {
  const TelaNovaOcorrencia({super.key});

  @override
  State<TelaNovaOcorrencia> createState() => _TelaNovaOcorrenciaState();
}

class _TelaNovaOcorrenciaState extends State<TelaNovaOcorrencia> {
  // Controle do Formulário
  final _tituloController = TextEditingController();
  final _descricaoController = TextEditingController();
  bool _isEnviando = false;

  List<dynamic> _categoriasJson = [];
  bool _carregandoCategorias = true;
  String? _tipoSelecionado;

  File? _imageFile;
  final ImagePicker _picker = ImagePicker();
  bool _analisandoIA = false;
  String _mensagemIA = '';
  bool _alertaIA = false;

  LatLng? _posicaoOriginal; // Onde o GPS real do celular está
  LatLng? _posicaoMarcador; // Onde o pino está atualmente (pode ser ajustado)
  bool _buscandoGPS = true;
  String _enderecoFormatado = "Buscando endereço aproximado...";
  final double _raioMaximoMetros = 100.0;

  @override
  void initState() {
    super.initState();
    _carregarCategorias();
    _carregarGPS();
  }

  Future<void> _buscarEndereco(LatLng posicao) async {
    try {
      List<Placemark> placemarks = await placemarkFromCoordinates(
        posicao.latitude,
        posicao.longitude,
      );

      if (placemarks.isNotEmpty) {
        Placemark lugar = placemarks.first;
        setState(() {
          // Monta o endereço: "Rua X, 123 - Bairro Y"
          _enderecoFormatado =
              '${lugar.thoroughfare ?? "Rua desconhecida"}, ${lugar.subThoroughfare ?? "S/N"} - ${lugar.subLocality ?? ""}';
        });
      }
    } catch (e) {
      setState(() {
        _enderecoFormatado = "Endereço não encontrado pelo satélite.";
      });
    }
  }

  void _aoMoverPinoDoMapa(TapPosition tapPosition, LatLng novaPosicao) {
    if (_posicaoOriginal == null) return;

    // Calcula a distância exata em metros entre o GPS real e onde ele clicou
    double distanciaMetros = Geolocator.distanceBetween(
      _posicaoOriginal!.latitude,
      _posicaoOriginal!.longitude,
      novaPosicao.latitude,
      novaPosicao.longitude,
    );

    if (distanciaMetros > _raioMaximoMetros) {
      //  Passou de 100 metros
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '⚠️ Limite excedido! Você só pode ajustar o local em até ${_raioMaximoMetros.toInt()} metros da sua posição real.',
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );

      // Força o pino a voltar pro lugar original se passar as margens
      setState(() {
        _posicaoMarcador = _posicaoOriginal;
      });
      _buscarEndereco(_posicaoOriginal!);
    } else {
      // DENTRO DO LIMITE: Aceita a nova posição e atualiza o texto da rua
      setState(() {
        _posicaoMarcador = novaPosicao;
        _enderecoFormatado = "Calculando novo endereço...";
      });
      _buscarEndereco(novaPosicao);
    }
  }

  Future<void> _logarFalhaDaIA(
    File imagemRejeitada,
    String categoriaEsperada,
    List<String> tagsEncontradas,
  ) async {
    try {
      String nomeArquivo =
          'rejeitadas/${DateTime.now().millisecondsSinceEpoch}_${path.basename(imagemRejeitada.path)}';
      Reference ref = FirebaseStorage.instance.ref().child(nomeArquivo);
      UploadTask uploadTask = ref.putFile(imagemRejeitada);
      TaskSnapshot snapshot = await uploadTask;
      String urlImagem = await snapshot.ref.getDownloadURL();

      await FirebaseFirestore.instance.collection('logs_ia_rejeitados').add({
        'data_hora': FieldValue.serverTimestamp(),
        'categoria_selecionada_pelo_usuario': categoriaEsperada,
        'tags_que_a_ia_viu': tagsEncontradas,
        'url_imagem': urlImagem,
        'status_revisao': 'pendente',
      });

      print('Log de IA calibrado e salvo com sucesso!');
    } catch (e) {
      print('Erro ao salvar log da IA: $e');
    }
  }

  // --- CARREGAMENTO DO JSON ---
  Future<void> _carregarCategorias() async {
    try {
      final String jsonString = await rootBundle.loadString(
        'assets/categorias_tags.json',
      );
      final data = jsonDecode(jsonString);
      setState(() {
        _categoriasJson = data['categorias'];
        _carregandoCategorias = false;
      });
    } catch (e) {
      print('Erro ao carregar categorias: $e');
      _mostrarErro('Falha ao carregar lista de categorias.');
      setState(() => _carregandoCategorias = false);
    }
  }

  // --- GPS ---
  Future<void> _carregarGPS() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) throw Exception('GPS desativado');

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          throw Exception('Permissão negada');
        }
      }

      Position pos = await Geolocator.getCurrentPosition();

      setState(() {
        _posicaoOriginal = LatLng(pos.latitude, pos.longitude);
        _posicaoMarcador = _posicaoOriginal; // O pino nasce no mesmo lugar
        _buscandoGPS = false;
      });

      // Dispara a busca do nome da rua logo que acha o GPS
      _buscarEndereco(_posicaoOriginal!);
    } catch (e) {
      setState(() => _buscandoGPS = false);
      _mostrarErro('Não foi possível obter sua localização.');
    }
  }

  void _mostrarOpcoesDeImagem() {
    if (_tipoSelecionado == null) {
      _mostrarErro(
        'Por favor, selecione primeiro o Tipo de Problema antes de adicionar a foto.',
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt, color: Colors.blue),
                title: const Text('Tirar foto agora'),
                onTap: () {
                  Navigator.pop(context);
                  _capturarImagem(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library, color: Colors.blue),
                title: const Text('Escolher da galeria'),
                onTap: () {
                  Navigator.pop(context);
                  _capturarImagem(ImageSource.gallery);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _capturarImagem(ImageSource fonte) async {
    XFile? pickedFile;
    try {
      pickedFile = await _picker.pickImage(
        source: fonte,
        imageQuality: 50,
        maxWidth: 1280,
        maxHeight: 1280,
      );
    } catch (e) {
      print('Erro ao abrir câmera/galeria: $e');
      _mostrarErro(
        fonte == ImageSource.camera
            ? 'Permissão de câmera negada. Acesse Configurações > Aplicativos > ${"Zeladoria Cidadã"} > Permissões e habilite a Câmera.'
            : 'Permissão de galeria negada. Acesse Configurações > Aplicativos > ${"Zeladoria Cidadã"} > Permissões e habilite Fotos.',
      );
      return;
    }

    if (pickedFile == null) {
      if (fonte == ImageSource.camera) {
        _mostrarErro(
          'Não foi possível acessar a câmera. No seu celular, vá em Configurações > Aplicativos > Zeladoria Cidadã > Permissões e habilite a Câmera.',
        );
      }
      return;
    }

    setState(() {
      _imageFile = File(pickedFile!.path);
      _analisandoIA = true;
      _mensagemIA = 'Analisando foto com a categoria selecionada...';
      _alertaIA = false;
    });

    await _validarImagemComIA(File(pickedFile.path));
  }

  Future<void> _validarImagemComIA(File imagem) async {
    try {
      final categoriaAtual = _categoriasJson.firstWhere(
        (cat) => cat['nome'] == _tipoSelecionado,
      );
      List<String> tagsDaCategoria = List<String>.from(
        categoriaAtual['tags'],
      ).map((e) => e.toLowerCase()).toList();

      if (categoriaAtual['id'] == 99) {
        for (var cat in _categoriasJson) {
          if (cat['id'] != 99) {
            tagsDaCategoria.addAll(
              List<String>.from(cat['tags']).map((e) => e.toLowerCase()),
            );
          }
        }
      }

      final inputImage = InputImage.fromFile(imagem);
      final options = ImageLabelerOptions(confidenceThreshold: 0.5);
      final imageLabeler = ImageLabeler(options: options);

      final List<ImageLabel> labels = await imageLabeler.processImage(
        inputImage,
      );
      bool imagemValida = false;

      print('\n====== 🔍 INÍCIO DA ANÁLISE DO ML KIT ======');
      print('Categoria: $_tipoSelecionado');
      for (ImageLabel label in labels) {
        final tagEncontrada = label.label.toLowerCase();
        print(
          '🏷️ A IA viu: "$tagEncontrada" | Certeza: ${(label.confidence * 100).toStringAsFixed(1)}%',
        );
        if (tagsDaCategoria.any(
          (tagRequerida) => tagEncontrada.contains(tagRequerida),
        )) {
          imagemValida = true;
        }
      }

      imageLabeler.close();

      if (imagemValida) {
        setState(() {
          _analisandoIA = false;
          _alertaIA = false;
          _mensagemIA =
              '✅ Identificação bem-sucedida: a foto corresponde ao tipo de ocorrência relatada.';
        });
      } else {
        setState(() {
          _analisandoIA = false;
          _alertaIA = true;
          _mensagemIA =
              '⚠️ Divergência detectada: a imagem parece não corresponder à categoria selecionada. Você deseja revisar a foto ou manter o envio?';
        });

        List<String> tagsQueAIAViu = labels
            .map((e) => e.label.toLowerCase())
            .toList();

        _logarFalhaDaIA(imagem, _tipoSelecionado!, tagsQueAIAViu);
      }
    } catch (e) {
      print('Erro no ML Kit / IA: $e');
      setState(() {
        _analisandoIA = false;
        _mensagemIA = '';
      });
      _mostrarErro('Erro ao processar IA. Tente novamente.');
    }
  }
  
  Future<void> _enviarOcorrencia() async {
    if (_tipoSelecionado == null ||
        _tituloController.text.isEmpty ||
        _imageFile == null) {
      _mostrarErro('Preencha os campos obrigatórios e adicione uma foto.');
      return;
    }
    if (_posicaoMarcador == null) {
      _mostrarErro('Aguarde o GPS encontrar sua localização.');
      return;
    }

    setState(() => _isEnviando = true);

    try {
      final int idCategoria = _categoriasJson.firstWhere(
        (cat) => cat['nome'] == _tipoSelecionado,
      )['id'];

      String nomeArquivo =
          'ocorrencia_${DateTime.now().millisecondsSinceEpoch}.jpg';
      Reference ref = FirebaseStorage.instance.ref().child(
        'ocorrencias/$nomeArquivo',
      );
      await ref.putFile(_imageFile!);
      String urlFoto = await ref.getDownloadURL();

      // Monta o DTO com a posição final do pino ajustado
      Map<String, dynamic> novaOcorrenciaDto = {
        'titulo': _tituloController.text.trim(),
        'descricao': _descricaoController.text.trim(),
        'categoria': idCategoria,
        'latitude': _posicaoMarcador!.latitude,
        'longitude': _posicaoMarcador!.longitude,
        'fotoUrl': urlFoto,
      };

      final prefs = await SharedPreferences.getInstance();
      final tokenJwt = prefs.getString('jwt_token');
      final baseUrl = dotenv.env['API_BASE_URL'] ?? '';
      final urlApi = Uri.parse(
        '$baseUrl/Ocorrencias'.replaceAll('//Ocorrencias', '/Ocorrencias'),
      );

      final response = await http
          .post(
            urlApi,
            headers: {
              'Content-Type': 'application/json; charset=UTF-8',
              'Authorization': 'Bearer $tokenJwt',
            },
            body: jsonEncode(novaOcorrenciaDto),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 201 || response.statusCode == 200) {
        await FirebaseAnalytics.instance.logEvent(
          name: 'ocorrencia_registrada',
          parameters: {
            'categoria': _tipoSelecionado ?? 'Desconhecida',
            'usou_camera': _imageFile != null ? 'sim' : 'nao',
          },
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Ocorrência enviada! Você ganhou +10 pontos!'),
              backgroundColor: Colors.green,
            ),
          );
          Navigator.pop(context);
        }
      } else if (response.statusCode == 401) {
        if (mounted) await tratarSessaoExpirada(context);
      } else {
        throw Exception(response.body);
      }
    } catch (e) {
      _mostrarErro('Falha: $e');
    } finally {
      if (mounted) setState(() => _isEnviando = false);
    }
  }

  void _mostrarErro(String mensagem) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensagem), backgroundColor: Colors.red),
    );
  }

  InputDecoration _estiloModerno(String label, {IconData? icone}) {
    return InputDecoration(
      labelText: label,
      prefixIcon: icone != null
          ? Icon(icone, color: Theme.of(context).colorScheme.primary)
          : null,
      filled: true,
      fillColor: Colors.grey.shade100,
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: Theme.of(context).colorScheme.primary,
          width: 2,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.red, width: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Novo Relato')),
      body: _carregandoCategorias
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. TIPO DE PROBLEMA
                  DropdownButtonFormField<String>(
                    decoration: _estiloModerno(
                      'Tipo de Problema',
                      icone: Icons.category,
                    ),
                    value: _tipoSelecionado,
                    icon: const Icon(
                      Icons.keyboard_arrow_down,
                      color: Colors.grey,
                    ),
                    items: _categoriasJson.map<DropdownMenuItem<String>>((cat) {
                      return DropdownMenuItem<String>(
                        value: cat['nome'],
                        child: Text(cat['nome']),
                      );
                    }).toList(),
                    onChanged: _isEnviando
                        ? null
                        : (novoValor) {
                            setState(() {
                              _tipoSelecionado = novoValor;
                              _imageFile = null;
                              _mensagemIA = '';
                            });
                          },
                  ),
                  const SizedBox(height: 20),

                  // 2. ÁREA DA FOTO
                  Center(
                    child: GestureDetector(
                      onTap: (_isEnviando || _analisandoIA)
                          ? null
                          : _mostrarOpcoesDeImagem,
                      child: _analisandoIA
                          ? Container(
                              height: 200,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Center(
                                child: CircularProgressIndicator(),
                              ),
                            )
                          : _imageFile != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.file(
                                _imageFile!,
                                height: 200,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            )
                          : Container(
                              height: 200,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.blue.shade200,
                                  style: BorderStyle.solid,
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.camera_alt,
                                    size: 60,
                                    color: Colors.blue.shade400,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Toque para fotografar o problema',
                                    style: TextStyle(
                                      color: Colors.blue.shade800,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),

                  // MENSAGEM DA IA
                  if (_mensagemIA.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12.0),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _alertaIA
                              ? Colors.orange.shade100
                              : Colors.green.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _alertaIA
                                  ? Icons.warning_amber_rounded
                                  : Icons.check_circle_outline,
                              color: _alertaIA
                                  ? Colors.orange.shade800
                                  : Colors.green.shade800,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _mensagemIA,
                                style: TextStyle(
                                  color: _alertaIA
                                      ? Colors.orange.shade900
                                      : Colors.green.shade900,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),

                  // 3. TÍTULO
                  TextField(
                    controller: _tituloController,
                    enabled: !_isEnviando,
                    decoration:
                        _estiloModerno(
                          'Título Breve',
                          icone: Icons.title,
                        ).copyWith(
                          hintText: 'Ex: Buraco na faixa da direita',
                          hintStyle: TextStyle(color: Colors.grey.shade400),
                        ),
                  ),
                  const SizedBox(height: 20),

                  // 4. DESCRIÇÃO
                  TextField(
                    controller: _descricaoController,
                    enabled: !_isEnviando,
                    maxLines: 4,
                    decoration: _estiloModerno(
                      'Descrição Detalhada (Opcional)',
                    ).copyWith(alignLabelWithHint: true),
                  ),
                  const SizedBox(height: 30),

                  // 5. ÁREA DO MAPA (COM GEOCODIFICAÇÃO)
                  const Text(
                    'Localização do problema',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 5),
                  // O Endereço Bonito e a Instrução de toque
                  Text(
                    _enderecoFormatado,
                    style: TextStyle(
                      color: Colors.blue.shade800,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    'Toque no mapa para ajustar o pino (limite: ${_raioMaximoMetros.toInt()}m).',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 10),

                  Container(
                    height: 200, // Aumentado um pouco para facilitar o clique
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: _buscandoGPS
                          ? const Center(child: CircularProgressIndicator())
                          : _posicaoMarcador == null
                          ? const Center(
                              child: Text(
                                'GPS indisponível',
                                style: TextStyle(color: Colors.red),
                              ),
                            )
                          : FlutterMap(
                              options: MapOptions(
                                initialCenter: _posicaoOriginal!,
                                initialZoom: 16.0,
                                // GATILHO DA CERCA VIRTUAL AO TOCAR NO MAPA
                                onTap: _aoMoverPinoDoMapa,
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
                                      point:
                                          _posicaoMarcador!, // A posição movível
                                      width: 80,
                                      height: 80,
                                      child: const Icon(
                                        Icons.location_on,
                                        color: Colors.red,
                                        size: 50,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 40),
                  
                  _isEnviando
                      ? const Center(child: CircularProgressIndicator())
                      : ElevatedButton.icon(
                          onPressed: _enviarOcorrencia,
                          icon: const Icon(Icons.send_rounded),
                          label: const Text(
                            'Enviar para a Prefeitura',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
    );
  }
}
