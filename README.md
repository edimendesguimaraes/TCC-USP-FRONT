# Zeladoria Indaiatuba — Aplicativo Mobile (TCC Front-end)

Aplicativo mobile desenvolvido em **Flutter** como parte do Trabalho de Conclusão de Curso (TCC) de MBA. O projeto é o front-end de uma plataforma de **zeladoria urbana**, permitindo que cidadãos registrem ocorrências (problemas urbanos) na cidade de Indaiatuba/SP e acompanhem o andamento das suas solicitações.

---

## Sobre o Projeto

A plataforma de Zeladoria Indaiatuba conecta cidadãos à gestão municipal, facilitando o reporte de problemas urbanos como buracos, iluminação pública, limpeza de vias, entre outros. O aplicativo utiliza geolocalização, reconhecimento de imagem por IA e notificações em tempo real para tornar o processo ágil e eficiente.

Este repositório contém **apenas o front-end mobile**. O back-end (API REST) é mantido em repositório separado.

---

## Funcionalidades

- **Autenticação** via Firebase Auth com Google Sign-In
- **Registro de ocorrências** com título, descrição, categoria, foto e localização (GPS)
- **Classificação automática por IA** da imagem anexada utilizando Google ML Kit (Image Labeling)
- **Mapa interativo** para visualizar e confirmar a localização da ocorrência (Flutter Map + OpenStreetMap)
- **Geocodificação reversa** para exibir o endereço a partir das coordenadas GPS
- **Acompanhamento de ocorrências** do próprio usuário com status atualizado em tempo real
- **Sistema de pontuação** (gamificação) para incentivar o engajamento dos cidadãos
- **Notificações push** via Firebase Cloud Messaging (FCM) para alertar o usuário sobre atualizações nas ocorrências
- **Painel administrativo** para gestores visualizarem e gerenciarem todas as ocorrências registradas
- **Dashboard administrativo** com métricas e indicadores
- **Monitoramento e analytics** com Firebase Analytics e Firebase Crashlytics

---

## Tecnologias e Dependências

| Tecnologia                     | Uso                                        |
| ------------------------------ | ------------------------------------------ |
| Flutter / Dart                 | Framework principal do aplicativo          |
| Firebase Core                  | Inicialização e base dos serviços Firebase |
| Firebase Auth                  | Autenticação de usuários                   |
| Firebase Storage               | Armazenamento de fotos das ocorrências     |
| Firebase Messaging (FCM)       | Notificações push                          |
| Firebase Analytics             | Rastreamento de eventos e uso              |
| Firebase Crashlytics           | Monitoramento de erros em produção         |
| Cloud Firestore                | Banco de dados em tempo real               |
| Google Sign-In                 | Login social com Google                    |
| Google ML Kit – Image Labeling | Classificação de imagens por IA            |
| Flutter Map                    | Mapa interativo baseado em OpenStreetMap   |
| Geolocator                     | Acesso ao GPS do dispositivo               |
| Geocoding                      | Geocodificação e geocodificação reversa    |
| Image Picker                   | Captura e seleção de fotos                 |
| HTTP                           | Comunicação com a API REST back-end        |
| Shared Preferences             | Armazenamento local de preferências        |
| Flutter Dotenv                 | Gerenciamento de variáveis de ambiente     |
| JWT Decoder                    | Decodificação de tokens JWT                |

---

## Pré-requisitos

- [Flutter SDK](https://docs.flutter.dev/get-started/install) `^3.11.0`
- Dart `^3.11.0`
- Conta e projeto configurado no [Firebase Console](https://console.firebase.google.com/)
- Arquivo `google-services.json` configurado em `android/app/`
- Arquivo `.env` na raiz do projeto com as variáveis de ambiente necessárias

---

## Configuração do Ambiente

1. **Clone o repositório:**

   ```bash
   git clone <url-do-repositório>
   cd tcc_app
   ```

2. **Instale as dependências:**

   ```bash
   flutter pub get
   ```

3. **Configure as variáveis de ambiente:**

   Copie o arquivo de exemplo e preencha com os valores reais:

   ```bash
   cp .env.example .env
   ```

   ```env
   API_BASE_URL=https://seu-servidor/api
   ```

4. **Configure o Firebase:**
   - Faça o download do `google-services.json` no Firebase Console e coloque em `android/app/`
   - Copie o exemplo e preencha com os dados do seu projeto, ou execute `flutterfire configure`:
     ```bash
     cp lib/firebase_options.dart.example lib/firebase_options.dart
     ```
   - Para o keystore de assinatura Android, copie o exemplo:
     ```bash
     cp android/key.properties.example android/key.properties
     ```

5. **Execute o aplicativo:**
   ```bash
   flutter run
   ```

---

## Estrutura de Telas

| Arquivo                        | Tela                                      |
| ------------------------------ | ----------------------------------------- |
| `tela_login.dart`              | Tela de autenticação (login com Google)   |
| `tela_painel.dart`             | Painel principal do usuário (home)        |
| `tela_nova_ocorrencia.dart`    | Formulário de registro de nova ocorrência |
| `tela_minhas_ocorrencias.dart` | Lista de ocorrências do usuário logado    |
| `tela_admin_ocorrencias.dart`  | Gerenciamento de ocorrências (admin)      |
| `tela_dashboard_admin.dart`    | Dashboard com métricas (admin)            |

---

## Arquitetura

O projeto segue uma arquitetura baseada em **Widgets Stateful/Stateless** do Flutter, com comunicação direta à API REST via HTTP e integração com os serviços Firebase. As variáveis de configuração são carregadas via `flutter_dotenv` para separar configurações sensíveis do código-fonte.

---

## Repositório do Back-end

Este aplicativo consome uma API REST desenvolvida separadamente. Consulte o repositório do back-end para mais informações sobre os endpoints disponíveis.

---
