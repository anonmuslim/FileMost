import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr/qr.dart' as qr;
import 'services/filemost_api.dart';

import 'app_config.dart';
import 'services/cloud_transfer_service.dart';

const _ink = Color(0xFF172235);
const _muted = Color(0xFF68758A);
const _blue = Color(0xFF356AE6);
const _bg = Color(0xFFF4F7FC);
const _line = Color(0xFFE5EAF2);

class FileMostApp extends StatefulWidget {
  const FileMostApp({super.key});

  @override
  State<FileMostApp> createState() => _FileMostAppState();
}

class _FileMostAppState extends State<FileMostApp> {
  void _configured() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FileMost',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _blue,
          brightness: Brightness.light,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: _bg,
        appBarTheme: const AppBarTheme(
          backgroundColor: _bg,
          foregroundColor: _ink,
          surfaceTintColor: Colors.transparent,
          centerTitle: false,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: _line),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF7F9FD),
          hintStyle: const TextStyle(color: Color(0xFF9AA5B5)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 17,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _blue, width: 1.5),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _blue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: _ink,
            side: const BorderSide(color: _line),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ),
      home: AppConfig.isConfigured
          ? const _AuthGate()
          : _ConfigurationPage(onConfigured: _configured),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: FileMostApi.authenticated,
      builder: (context, isAuthenticated, _) {
        if (!isAuthenticated) {
          // A session can expire while Send/Receive is open; return to sign-in.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            Navigator.of(context).popUntil((route) => route.isFirst);
          });
          return const _EmailCodePage();
        }
        return const HomePage();
      },
    );
  }
}

class _ConfigurationPage extends StatefulWidget {
  const _ConfigurationPage({required this.onConfigured});

  final VoidCallback onConfigured;

  @override
  State<_ConfigurationPage> createState() => _ConfigurationPageState();
}

class _ConfigurationPageState extends State<_ConfigurationPage> {
  final _url = TextEditingController(text: AppConfig.serverUrl);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AppConfig.save(_url.text);
      if (!mounted) return;
      widget.onConfigured();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('FormatException: ', '');
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(22),
              children: [
                const _Brand(),
                const SizedBox(height: 28),
                const Text(
                  'Подключим FileMost',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 9),
                const Text(
                  'Укажи адрес собственного FileMost Server. '
                  'Один и тот же сервер используется приложениями Android, Linux и Windows.',
                  style: TextStyle(color: _muted, height: 1.5),
                ),
                const SizedBox(height: 20),
                _Surface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Адрес FileMost Server',
                        style: TextStyle(color: _ink, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _url,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          hintText: 'https://files.example.com',
                          prefixIcon: Icon(Icons.link_rounded),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: const TextStyle(color: Color(0xFFB42318)),
                        ),
                      ],
                      const SizedBox(height: 17),
                      FilledButton(
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Сохранить и продолжить'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 15),
                _Surface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'Откуда взять адрес?',
                        style: TextStyle(color: _ink, fontWeight: FontWeight.w900),
                      ),
                      SizedBox(height: 7),
                      Text(
                        'Это HTTPS-адрес FileMost Server после его размещения на публичном сервере. '
                        'Настройка сервера и отправки почты выполняется отдельно, один раз.',
                        style: TextStyle(color: _muted, height: 1.5),
                      ),
                      SizedBox(height: 10),
                      Text(
                        'Не вводи здесь пароль почты, SMTP-пароль или APP_SECRET. '
                        'Приложению нужен только публичный адрес API.',
                        style: TextStyle(
                          color: Color(0xFF9B5B19),
                          height: 1.45,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmailCodePage extends StatefulWidget {
  const _EmailCodePage();

  @override
  State<_EmailCodePage> createState() => _EmailCodePageState();
}

class _EmailCodePageState extends State<_EmailCodePage> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final email = _email.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _error = 'Проверь адрес электронной почты.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FileMostApi.instance.requestEmailCode(email);
      if (!mounted) return;
      setState(() {
        _sent = true;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyCode() async {
    final email = _email.text.trim();
    final code = _code.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Введи шестизначный код из письма.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FileMostApi.instance.verifyEmailCode(
        emailAddress: email,
        code: code,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyError(Object error) {
    final value = error.toString();
    if (value.contains('rate limit')) {
      return 'Слишком много запросов. Попробуй немного позже.';
    }
    return value.replaceFirst('FileMostApiException: ', '');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(22),
              children: [
                const _Brand(),
                const SizedBox(height: 30),
                const Text(
                  'Файлы рядом.\nДаже через интернет.',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 34,
                    height: 1.12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Войди или создай аккаунт через Gmail или любую почту. '
                  'Пароль не нужен — отправим одноразовый шестизначный код.',
                  style: TextStyle(color: _muted, height: 1.5, fontSize: 15),
                ),
                const SizedBox(height: 24),
                _Surface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Электронная почта',
                        style: TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 9),
                      TextField(
                        controller: _email,
                        enabled: !_sent && !_busy,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(
                          hintText: 'name@example.com',
                          prefixIcon: Icon(Icons.mail_outline_rounded),
                        ),
                      ),
                      if (_sent) ...[
                        const SizedBox(height: 17),
                        const Text(
                          'Код из письма',
                          style: TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 9),
                        TextField(
                          controller: _code,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          maxLength: 6,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 8,
                          ),
                          decoration: const InputDecoration(
                            hintText: '000000',
                            counterText: '',
                          ),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          style: const TextStyle(color: Color(0xFFB42318)),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : _sent
                                ? _verifyCode
                                : _sendCode,
                        child: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(_sent ? 'Подтвердить и войти' : 'Получить код'),
                      ),
                      if (_sent) ...[
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                    _sent = false;
                                    _code.clear();
                                  }),
                          child: const Text('Изменить адрес почты'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const Center(
                  child: Text(
                    'Один аккаунт для Android, Linux и Windows',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final email = FileMostApi.instance.email;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 32),
              children: [
                Row(
                  children: [
                    const Expanded(child: _Brand()),
                    IconButton(
                      tooltip: 'Выйти',
                      onPressed: () => FileMostApi.instance.signOut(),
                      icon: const Icon(Icons.logout_rounded, color: _muted),
                    ),
                  ],
                ),
                const SizedBox(height: 25),
                Text(
                  'Привет!',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  email,
                  style: const TextStyle(color: _muted, fontSize: 14),
                ),
                const SizedBox(height: 25),
                _ActionCard(
                  icon: Icons.send_rounded,
                  title: 'Отправить файлы',
                  subtitle: 'Введи шестизначный код получателя',
                  color: const Color(0xFFEAF0FF),
                  iconColor: _blue,
                  onTap: () => _open(context, const SendPage()),
                ),
                const SizedBox(height: 13),
                _ActionCard(
                  icon: Icons.download_rounded,
                  title: 'Получить файлы',
                  subtitle: 'Создай код и отправь его другому устройству',
                  color: const Color(0xFFE8F7F1),
                  iconColor: const Color(0xFF16845B),
                  onTap: () => _open(context, const ReceivePage()),
                ),
                const SizedBox(height: 20),
                _Surface(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Icon(Icons.cloud_done_outlined,
                          color: Color(0xFF16845B), size: 25),
                      SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Передача через интернет',
                              style: TextStyle(
                                color: _ink,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            SizedBox(height: 5),
                            Text(
                              'Устройства могут находиться в разных сетях. '
                              'Файлы временно проходят через приватное облачное '
                              'хранилище и доступны только участникам пары.',
                              style: TextStyle(color: _muted, height: 1.45),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 13),
                const Text(
                  'Лимит облачной передачи — 1 ГБ на файл.',
                  style: TextStyle(color: _muted, fontSize: 12, height: 1.4),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SendPage extends StatefulWidget {
  const SendPage({super.key});

  @override
  State<SendPage> createState() => _SendPageState();
}

class _SendPageState extends State<SendPage> {
  final _code = TextEditingController();
  final _message = TextEditingController();
  final _service = CloudTransferService();
  final List<PlatformFile> _files = [];
  PairingSession? _session;
  bool _connecting = false;
  bool _sending = false;
  String _status = 'Введи код, который показан на устройстве-получателе.';
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _pickFiles() async {
    try {
      final result = await FilePicker.pickFiles();
      if (result.isEmpty || !mounted) return;
      setState(() {
        _files
          ..clear()
          ..addAll(result);
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = 'Не удалось выбрать файлы: $error');
    }
  }

  Future<void> _connect() async {
    setState(() {
      _connecting = true;
      _session = null;
      _error = null;
      _status = 'Проверяем код…';
    });
    try {
      final session = await _service.joinPairing(_code.text);
      if (!mounted) return;
      setState(() {
        _session = session;
        _status = 'Подключено. Теперь можно отправлять.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _status = 'Не удалось подключиться.';
        _error = error.toString().replaceFirst('FileMostApiException: ', '');
      });
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _scanQr() async {
    final scanned = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const _QrScanPage()),
    );
    if (!mounted || scanned == null) return;
    _code.text = scanned;
    await _connect();
  }

  Future<void> _send() async {
    final session = _session;
    if (session == null) {
      setState(() => _error = 'Сначала подключись по коду.');
      return;
    }
    if (_files.isEmpty && _message.text.trim().isEmpty) {
      setState(() => _error = 'Добавь файлы или напиши сообщение.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
      _status = 'Отправляем…';
    });
    try {
      var sent = 0;
      final total = _files.length + (_message.text.trim().isNotEmpty ? 1 : 0);
      if (_message.text.trim().isNotEmpty) {
        await _service.sendText(
          sessionId: session.id,
          text: _message.text.trim(),
        );
        sent++;
      }
      for (final item in _files) {
        final length = item.lengthSync() ?? await item.length();
        if (length == null) {
          throw FormatException('Не удалось определить размер файла ${item.name}.');
        }
        if (length > CloudTransferService.maxFileBytes) {
          throw FormatException(
            'Файл ${item.name} больше 1 ГБ. Для облачной отправки выбери файл поменьше.',
          );
        }
        await _service.sendFile(
          sessionId: session.id,
          stream: item.readAsByteStream(),
          length: length,
          fileName: item.name,
        );
        sent++;
        if (mounted) {
          setState(() => _status = 'Отправлено $sent из $total');
        }
      }
      if (!mounted) return;
      setState(() {
        _status = 'Готово! Все файлы отправлены.';
        _files.clear();
        _message.clear();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Отправить')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: [
              const _PageIntro(
                icon: Icons.send_rounded,
                title: 'Кому отправляем?',
                subtitle: 'Введи шесть цифр с экрана «Получить» на другом устройстве.',
              ),
              const SizedBox(height: 18),
              _Surface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Код получателя',
                        style: TextStyle(color: _ink, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 9),
                    TextField(
                      controller: _code,
                      enabled: _session == null && !_connecting && !_sending,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      maxLength: 6,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      style: const TextStyle(
                        fontSize: 27,
                        color: _ink,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 10,
                      ),
                      decoration: const InputDecoration(
                        hintText: '000000',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: _connecting || _sending || _session != null
                          ? null
                          : _connect,
                      child: Text(_connecting ? 'Проверяем…' : 'Подключиться'),
                    ),
                    if (Platform.isAndroid || Platform.isIOS) ...[
                      const SizedBox(height: 9),
                      OutlinedButton.icon(
                        onPressed: _connecting || _sending || _session != null
                            ? null
                            : _scanQr,
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        label: const Text('Сканировать QR-код'),
                      ),
                    ],
                    if (_session != null) ...[
                      const SizedBox(height: 9),
                      const Row(
                        children: [
                          Icon(Icons.check_circle_rounded,
                              color: Color(0xFF16845B), size: 18),
                          SizedBox(width: 7),
                          Text('Устройство подключено',
                              style: TextStyle(
                                color: Color(0xFF16845B),
                                fontWeight: FontWeight.w700,
                              )),
                        ],
                      ),
                      TextButton(
                        onPressed: _sending
                            ? null
                            : () => setState(() {
                                  _session = null;
                                  _status =
                                      'Введи код, который показан на устройстве-получателе.';
                                  _error = null;
                                }),
                        child: const Text('Ввести другой код'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _Surface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Что отправить?',
                        style: TextStyle(color: _ink, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _sending ? null : _pickFiles,
                      icon: const Icon(Icons.attach_file_rounded),
                      label: Text(_files.isEmpty
                          ? 'Выбрать файлы'
                          : 'Выбрано файлов: ${_files.length}'),
                    ),
                    if (_files.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ..._files.map(
                        (file) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              const Icon(Icons.insert_drive_file_outlined,
                                  size: 17, color: _muted),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  file.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: _ink, fontSize: 13),
                                ),
                              ),
                              Text(
                                _formatBytes(file.lengthSync() ?? 0),
                                style: const TextStyle(color: _muted, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const Text('Или текстовое сообщение',
                        style: TextStyle(color: _ink, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _message,
                      minLines: 3,
                      maxLines: 6,
                      enabled: !_sending,
                      decoration: const InputDecoration(
                        hintText: 'Напиши сообщение…',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 15),
                    FilledButton.icon(
                      onPressed: _sending || _session == null ? null : _send,
                      icon: _sending
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.cloud_upload_outlined),
                      label: Text(_sending ? 'Отправляем…' : 'Отправить'),
                    ),
                    const SizedBox(height: 9),
                    Text(_status,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: _muted, fontSize: 12)),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFFB42318))),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Для интернет-передачи каждый файл должен быть не больше 1 ГБ.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ReceivePage extends StatefulWidget {
  const ReceivePage({super.key});

  @override
  State<ReceivePage> createState() => _ReceivePageState();
}

class _ReceivePageState extends State<ReceivePage> {
  final _service = CloudTransferService();
  final Set<String> _seen = {};
  final List<String> _saved = [];
  Timer? _timer;
  PairingSession? _session;
  bool _creating = true;
  bool _polling = false;
  String? _error;
  bool _senderConnected = false;

  @override
  void initState() {
    super.initState();
    _create();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _create() async {
    _timer?.cancel();
    if (mounted) {
      setState(() {
        _creating = true;
        _error = null;
        _session = null;
        _senderConnected = false;
        _seen.clear();
        _saved.clear();
      });
    }
    try {
      final session = await _service.createPairing();
      if (!mounted) return;
      setState(() {
        _session = session;
        _creating = false;
        _error = null;
      });
      _timer = Timer.periodic(
        const Duration(seconds: 3),
        (_) => _refresh(),
      );
      await _refresh();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = error.toString().replaceFirst('FileMostApiException: ', '');
      });
    }
  }

  Future<void> _refresh() async {
    final session = _session;
    if (session == null || _polling) return;
    _polling = true;
    try {
      final Map<String, dynamic> info;
      try {
        info = await _service.getSession(session.id);
      } on FileMostApiException catch (error) {
        // The code expired before anyone joined: ask the server for a new one.
        if (error.statusCode == 404) {
          _polling = false;
          await _create();
          return;
        }
        rethrow;
      }
      final connected = info['sender_id'] != null;
      if (mounted && connected != _senderConnected) {
        setState(() => _senderConnected = connected);
      }

      // The six-digit code is single-use and expires after ten minutes.
      // Issue a fresh one automatically if nobody joined in time.
      if (!connected && !DateTime.now().isBefore(session.expiresAt)) {
        _polling = false;
        await _create();
        return;
      }

      final items = await _service.listTransfers(session.id);
      for (final item in items) {
        final id = item['id'] as String;
        if (_seen.contains(id)) continue;
        final path = await _service.downloadAndSave(session.id, item);
        _seen.add(id);
        if (mounted) {
          setState(() => _saved.insert(0, path.split(Platform.pathSeparator).last));
        }
      }
    } catch (error) {
      if (mounted && _error == null) {
        setState(() => _error = 'Проблема при получении: $error');
      }
    } finally {
      _polling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return Scaffold(
      appBar: AppBar(title: const Text('Получить')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: [
              const _PageIntro(
                icon: Icons.download_rounded,
                title: 'Ждём файлы',
                subtitle: 'Открой FileMost на другом устройстве и введи этот код в разделе «Отправить».',
              ),
              const SizedBox(height: 18),
              _Surface(
                child: Column(
                  children: [
                    const Text(
                      'Твой код подключения',
                      style: TextStyle(color: _muted, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    if (_creating)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(),
                      )
                    else if (session != null)
                      SelectableText(
                        session.code,
                        style: const TextStyle(
                          color: _blue,
                          fontSize: 46,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 9,
                        ),
                      )
                    else
                      const Text(
                        'Не удалось создать код',
                        style: TextStyle(color: Color(0xFFB42318)),
                      ),
                    const SizedBox(height: 10),
                    if (session != null)
                      OutlinedButton.icon(
                        onPressed: () => Clipboard.setData(
                          ClipboardData(text: session.code),
                        ),
                        icon: const Icon(Icons.copy_rounded),
                        label: const Text('Скопировать код'),
                      )
                    else if (!_creating)
                      OutlinedButton.icon(
                        onPressed: _create,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Создать новый код'),
                      ),
                    if (session != null) ...[
                      const SizedBox(height: 16),
                      _QrCode(
                        data: CloudTransferService.pairingQrData(session.code),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'QR-код можно отсканировать в разделе «Отправить» на телефоне.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _muted, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _senderConnected
                              ? Icons.check_circle_rounded
                              : Icons.hourglass_bottom_rounded,
                          color: _senderConnected
                              ? const Color(0xFF16845B)
                              : _muted,
                          size: 18,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          _senderConnected ? 'Устройство подключено' : 'Ожидаем подключение…',
                          style: TextStyle(
                            color: _senderConnected
                                ? const Color(0xFF16845B)
                                : _muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Код действует 10 минут и используется один раз. '
                      'Если срок истечёт, FileMost автоматически создаст новый.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _muted, fontSize: 12, height: 1.4),
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                _Surface(
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Color(0xFFB42318)),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              _Surface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Полученные файлы',
                      style: TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 9),
                    if (_saved.isEmpty)
                      const Text(
                        'Пока ничего нет. Оставь этот экран открытым.',
                        style: TextStyle(color: _muted, height: 1.45),
                      )
                    else
                      ..._saved.map(
                        (name) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFFE8F7F1),
                            child: Icon(Icons.insert_drive_file_outlined,
                                color: Color(0xFF16845B)),
                          ),
                          title: Text(name,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: const Text('Сохранено в FileMost'),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QrScanPage extends StatefulWidget {
  const _QrScanPage();

  @override
  State<_QrScanPage> createState() => _QrScanPageState();
}

class _QrScanPageState extends State<_QrScanPage> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
  );
  bool _handled = false;

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null) continue;
      final code = CloudTransferService.parsePairingCode(raw);
      if (code != null) {
        _handled = true;
        Navigator.of(context).pop(code);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Сканировать QR-код'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(controller: _controller, onDetect: _onDetect),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 3),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
          const Positioned(
            left: 24,
            right: 24,
            bottom: 32,
            child: Text(
              'Наведи камеру на QR-код с экрана «Получить»',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QrCode extends StatelessWidget {
  const _QrCode({required this.data});

  final String data;

  @override
  Widget build(BuildContext context) {
    final code = qr.QrCode(
      payload: qr.QrPayload.fromString(data),
      errorCorrectLevel: qr.QrErrorCorrectLevel.medium,
    );
    return Semantics(
      label: 'QR-код для подключения',
      image: true,
      child: Center(
        child: Container(
          width: 200,
          height: 200,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _line),
          ),
          child: CustomPaint(painter: _QrPainter(code)),
        ),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.code) : image = qr.QrImage(code);

  final qr.QrCode code;
  final qr.QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    const quiet = 4;
    final modules = code.moduleCount + quiet * 2;
    final module = size.shortestSide / modules;
    final paint = Paint()
      ..color = const Color(0xFF111827)
      ..isAntiAlias = false;
    for (var row = 0; row < code.moduleCount; row++) {
      for (var col = 0; col < code.moduleCount; col++) {
        if (!image.isDark(row, col)) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            (col + quiet) * module,
            (row + quiet) * module,
            module + 0.2,
            module + 0.2,
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) =>
      oldDelegate.code != code;
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: const Color(0xFFEAF0FF),
            borderRadius: BorderRadius.circular(15),
          ),
          child: const Icon(Icons.swap_horiz_rounded, color: _blue, size: 29),
        ),
        const SizedBox(width: 11),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'FileMost',
              style: TextStyle(
                color: _ink,
                fontSize: 23,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.6,
              ),
            ),
            Text(
              'Файлы без границ',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
          ],
        ),
      ],
    );
  }
}

class _Surface extends StatelessWidget {
  const _Surface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: child,
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.iconColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(19),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Icon(icon, color: iconColor, size: 28),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        )),
                    const SizedBox(height: 4),
                    Text(subtitle,
                        style: const TextStyle(color: _muted, fontSize: 13)),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded,
                  color: Color(0xFF9AA5B5), size: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageIntro extends StatelessWidget {
  const _PageIntro({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: const Color(0xFFEAF0FF),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Icon(icon, color: _blue, size: 25),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 23,
                    fontWeight: FontWeight.w900,
                  )),
              const SizedBox(height: 4),
              Text(subtitle,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 13,
                    height: 1.45,
                  )),
            ],
          ),
        ),
      ],
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes Б';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} КБ';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} ГБ';
}
