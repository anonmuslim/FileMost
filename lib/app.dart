import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'services/lan_transfer_service.dart';

const _bg = Color(0xFF0B100D);
const _panel = Color(0xFF141D17);
const _panel2 = Color(0xFF1B2820);
const _green = Color(0xFF78E0A1);
const _muted = Color(0xFFA8B5AA);
const _line = Color(0xFF2A3A2F);

class FileMostApp extends StatelessWidget {
  const FileMostApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _green,
      brightness: Brightness.dark,
      surface: _panel,
    );
    return MaterialApp(
      title: 'FileMost',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: _bg,
        cardTheme: CardThemeData(
          color: _panel,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: _line),
          ),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: _bg,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: _panel2,
          hintStyle: const TextStyle(color: Colors.white38),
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
            borderSide: const BorderSide(color: _green, width: 1.4),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _green,
            foregroundColor: const Color(0xFF092012),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: const BorderSide(color: _line),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ),
      home: const HomePage(),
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
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 32),
              children: [
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: _green.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(17),
                      ),
                      child: const Icon(Icons.swap_horiz_rounded,
                          color: _green, size: 31),
                    ),
                    const SizedBox(width: 13),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('FileMost',
                            style: TextStyle(
                              fontSize: 25,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                            )),
                        Text('Файлы без границ',
                            style: TextStyle(color: _muted, fontSize: 13)),
                      ],
                    ),
                    const Spacer(),
                    const _Tag(label: 'LAN', icon: Icons.wifi_rounded),
                  ],
                ),
                const SizedBox(height: 42),
                const Text(
                  'Передавай.\nБез лишних проводов.',
                  style: TextStyle(
                    fontSize: 35,
                    height: 1.08,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.2,
                  ),
                ),
                const SizedBox(height: 13),
                const Text(
                  'Отправляй фото, видео, документы и текст '
                  'между Android, Linux и Windows.',
                  style: TextStyle(color: _muted, fontSize: 15, height: 1.5),
                ),
                const SizedBox(height: 28),
                _HomeAction(
                  icon: Icons.arrow_upward_rounded,
                  title: 'Отправить',
                  description: 'Выбрать файлы или написать сообщение',
                  primary: true,
                  onTap: () => _open(context, const SendPage()),
                ),
                const SizedBox(height: 13),
                _HomeAction(
                  icon: Icons.arrow_downward_rounded,
                  title: 'Получить',
                  description: 'Показать QR-код для подключения',
                  onTap: () => _open(context, const ReceivePage()),
                ),
                const SizedBox(height: 22),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.shield_moon_outlined,
                            color: _green, size: 23),
                        const SizedBox(width: 13),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Приватная передача в локальной сети',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14)),
                              SizedBox(height: 6),
                              Text(
                                'Сейчас устройства должны быть в одной Wi-Fi '
                                'сети. Подключение через разные сети и интернет '
                                'потребует отдельного публичного сервера.',
                                style: TextStyle(
                                    color: _muted, height: 1.45, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 27),
                const Center(
                  child: Text('FILEMOST  •  0.2.0',
                      style: TextStyle(
                        color: Colors.white30,
                        fontSize: 11,
                        letterSpacing: 1.7,
                        fontWeight: FontWeight.w700,
                      )),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeAction extends StatelessWidget {
  const _HomeAction({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: primary ? const Color(0xFF19291F) : _panel,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(19),
          child: Row(
            children: [
              Container(
                height: 52,
                width: 52,
                decoration: BoxDecoration(
                  color: _green.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: _green, size: 28),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text(description,
                        style: const TextStyle(color: _muted, fontSize: 13)),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded,
                  color: Colors.white54, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: _green.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: _green.withValues(alpha: 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: _green, size: 14),
          const SizedBox(width: 5),
          Text(label,
              style: const TextStyle(
                color: _green,
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.6,
              )),
        ],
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
  final List<PlatformFile> _files = [];
  TransferTarget? _target;
  bool _checking = false;
  bool _sending = false;
  double _progress = 0;
  String _status = 'Вставь код с экрана «Получить» на другом устройстве.';
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _message.dispose();
    super.dispose();
  }

  void _notice(String value) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(value)));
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
      _notice('Не удалось открыть файлы: $error');
    }
  }

  Future<void> _scan() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      _notice('На компьютере вставь код подключения вручную.');
      return;
    }
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const QrScannerPage()),
    );
    if (result == null || !mounted) return;
    _code.text = result;
    await _connect();
  }

  Future<void> _connect() async {
    setState(() {
      _checking = true;
      _target = null;
      _error = null;
      _status = 'Проверяем подключение…';
    });
    try {
      final target = TransferTarget.parse(_code.text);
      final online = await LanTransferService.checkConnection(target);
      if (!mounted) return;
      if (!online) {
        setState(() {
          _status = 'Устройство не отвечает.';
          _error = 'Проверь, что оба устройства в одной Wi-Fi сети, '
              'а экран «Получить» открыт.';
        });
        return;
      }
      setState(() {
        _target = target;
        _status = 'Устройство найдено. Можно отправлять.';
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _status = 'Не удалось подключиться.';
        _error = error.toString().replaceFirst('FormatException: ', '');
      });
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _send() async {
    final target = _target;
    final text = _message.text;
    if (target == null) {
      _notice('Сначала подключись к устройству-получателю.');
      return;
    }
    if (_files.isEmpty && text.trim().isEmpty) {
      _notice('Добавь файлы или введи текст для отправки.');
      return;
    }
    setState(() {
      _sending = true;
      _progress = 0;
      _error = null;
      _status = 'Подготавливаем передачу…';
    });

    try {
      final total = _files.length + (text.trim().isNotEmpty ? 1 : 0);
      var completed = 0;
      if (text.trim().isNotEmpty) {
        setState(() => _status = 'Отправляем текст…');
        await LanTransferService.sendText(target, text);
        completed++;
        if (mounted) setState(() => _progress = completed / total);
      }

      for (final item in _files) {
        if (!mounted) return;
        setState(() => _status = 'Отправляем ' + item.name + '…');
        final length = item.lengthSync() ?? await item.length();
        if (length == null) {
          throw FormatException('Не удалось прочитать размер файла: ' + item.name);
        }
        await LanTransferService.sendFile(
          target,
          name: item.name,
          length: length,
          fileStream: item.readAsByteStream(),
          onProgress: (part) {
            if (mounted) setState(() => _progress = (completed + part) / total);
          },
        );
        completed++;
      }
      if (!mounted) return;
      setState(() {
        _progress = 1;
        _status = 'Готово! Всё отправлено.';
      });
      _notice('Передача завершена успешно.');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _status = 'Передача прервана.';
        _error = error.toString().replaceFirst('Exception: ', '');
      });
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
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
            children: [
              const _Intro(
                icon: Icons.upload_rounded,
                title: 'Отправка файлов',
                subtitle: 'Подключись к получателю, затем выбери, что отправить.',
              ),
              const SizedBox(height: 20),
              _Section(
                title: '1. Подключение',
                subtitle: 'Вставь код FileMost или отсканируй QR-код.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _code,
                      minLines: 1,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        hintText: 'filemost://connect?host=…',
                        prefixIcon: Icon(Icons.link_rounded),
                      ),
                    ),
                    const SizedBox(height: 11),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _checking || _sending ? null : _connect,
                            icon: _checking
                                ? const SizedBox(
                                    width: 17,
                                    height: 17,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Color(0xFF092012)),
                                  )
                                : const Icon(Icons.link_rounded),
                            label: Text(_checking ? 'Проверяем…' : 'Подключиться'),
                          ),
                        ),
                        if (Platform.isAndroid || Platform.isIOS) ...[
                          const SizedBox(width: 9),
                          IconButton.filledTonal(
                            tooltip: 'Сканировать QR',
                            onPressed: _checking || _sending ? null : _scan,
                            icon: const Icon(Icons.qr_code_scanner_rounded),
                            style: IconButton.styleFrom(
                              backgroundColor: _panel2,
                              foregroundColor: _green,
                              fixedSize: const Size(54, 54),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          _target == null
                              ? Icons.info_outline_rounded
                              : Icons.check_circle_rounded,
                          color: _target == null ? _muted : _green,
                          size: 17,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            _status,
                            style: TextStyle(
                                color: _target == null ? _muted : _green,
                                fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 7),
                      Text(_error!,
                          style: const TextStyle(
                              color: Color(0xFFFF9C9C), fontSize: 13)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 13),
              _Section(
                title: '2. Что отправить?',
                subtitle: 'Можно выбрать несколько файлов и добавить текст.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _sending ? null : _pickFiles,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Выбрать файлы'),
                    ),
                    if (_files.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      ..._files.asMap().entries.map((entry) {
                        final index = entry.key;
                        final file = entry.value;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: _panel2,
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.insert_drive_file_outlined,
                                  color: _green, size: 20),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(file.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13)),
                                    Text(
                                      file.lengthSync() == null
                                          ? 'Размер не определён'
                                          : _bytes(file.lengthSync()!),
                                      style: const TextStyle(
                                          color: _muted, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Убрать',
                                onPressed: _sending
                                    ? null
                                    : () => setState(
                                        () => _files.removeAt(index)),
                                icon: const Icon(Icons.close_rounded, size: 18),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: _message,
                      minLines: 3,
                      maxLines: 6,
                      decoration: const InputDecoration(
                        hintText: 'Напиши сообщение (необязательно)…',
                        alignLabelWithHint: true,
                        prefixIcon: Padding(
                          padding: EdgeInsets.only(bottom: 52),
                          child: Icon(Icons.chat_bubble_outline_rounded),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 17),
              if (_sending || _progress > 0) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: _sending ? _progress : 1,
                    minHeight: 7,
                    backgroundColor: _panel2,
                    color: _green,
                  ),
                ),
                const SizedBox(height: 9),
                Text(_status,
                    style: const TextStyle(color: _muted, fontSize: 13)),
                const SizedBox(height: 12),
              ],
              FilledButton.icon(
                onPressed: _sending ? null : _send,
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Color(0xFF092012)),
                      )
                    : const Icon(Icons.send_rounded),
                label: Text(_sending ? 'Отправляем…' : 'Отправить'),
              ),
              const SizedBox(height: 12),
              const Text(
                'Передача работает, пока экран получателя открыт и устройства '
                'находятся в одной локальной сети.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white38, fontSize: 12, height: 1.4),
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
  final LanTransferService _service = LanTransferService();
  final List<ReceivedTransfer> _items = [];
  bool _starting = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service.received.listen((item) {
      if (mounted) setState(() => _items.insert(0, item));
    });
    _start();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      await _service.start();
      if (mounted) setState(() => _starting = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = error.toString().replaceFirst('SocketException: ', '');
      });
    }
  }

  Future<void> _stop() async {
    await _service.stop();
    if (mounted) setState(() {});
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: _service.pairingCode));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Код подключения скопирован.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final running = _service.isRunning;
    return Scaffold(
      appBar: AppBar(title: const Text('Получить')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
            children: [
              const _Intro(
                icon: Icons.download_rounded,
                title: 'Приём файлов',
                subtitle: 'Оставь экран открытым и подключи устройство-отправитель.',
              ),
              const SizedBox(height: 20),
              _Section(
                title: 'Код подключения',
                subtitle: running
                    ? 'Отсканируй QR-код на другом устройстве или скопируй ссылку.'
                    : 'Запусти приём, чтобы создать временный код.',
                child: Column(
                  children: [
                    if (_starting) ...[
                      const SizedBox(height: 24),
                      const CircularProgressIndicator(color: _green),
                      const SizedBox(height: 16),
                      const Text('Запускаем приём…',
                          style: TextStyle(color: _muted)),
                      const SizedBox(height: 24),
                    ] else if (_error != null) ...[
                      const Icon(Icons.wifi_off_rounded,
                          color: Color(0xFFFF9C9C), size: 36),
                      const SizedBox(height: 12),
                      Text(_error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: _muted)),
                      const SizedBox(height: 13),
                      FilledButton.icon(
                        onPressed: _start,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Повторить'),
                      ),
                    ] else if (running) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: QrImageView(
                          data: _service.pairingCode,
                          version: QrVersions.auto,
                          size: 220,
                          backgroundColor: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.wifi_rounded,
                              color: _green, size: 17),
                          const SizedBox(width: 7),
                          Text(
                            (_service.host ?? '') +
                                ':' +
                                (_service.port?.toString() ?? ''),
                            style: const TextStyle(
                                color: _green, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _copyCode,
                          icon: const Icon(Icons.copy_rounded),
                          label: const Text('Скопировать код подключения'),
                        ),
                      ),
                      const SizedBox(height: 9),
                      const Text(
                        'Оба устройства должны быть в одной Wi-Fi сети. '
                        'Код временный и перестанет работать после остановки приёма.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white38, fontSize: 12, height: 1.45),
                      ),
                      const SizedBox(height: 15),
                      TextButton.icon(
                        onPressed: _stop,
                        icon: const Icon(Icons.stop_circle_outlined),
                        label: const Text('Остановить приём'),
                        style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFFFA0A0)),
                      ),
                    ] else ...[
                      const Icon(Icons.pause_circle_outline_rounded,
                          color: _muted, size: 38),
                      const SizedBox(height: 12),
                      const Text('Приём остановлен',
                          style: TextStyle(color: _muted)),
                      const SizedBox(height: 13),
                      FilledButton.icon(
                        onPressed: _start,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Запустить приём'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _Section(
                title: 'Полученные данные',
                subtitle: _items.isEmpty
                    ? 'Здесь появятся принятые файлы и сообщения.'
                    : 'Принято: ' + _items.length.toString(),
                child: _items.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.inbox_outlined,
                                color: Colors.white30, size: 22),
                            SizedBox(width: 9),
                            Text('Пока ничего нет',
                                style: TextStyle(color: _muted)),
                          ],
                        ),
                      )
                    : Column(
                        children: _items.map((item) {
                          return Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 9),
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: _panel2,
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  item.isText
                                      ? Icons.chat_bubble_outline_rounded
                                      : Icons.insert_drive_file_outlined,
                                  color: _green,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(item.name,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w800)),
                                      const SizedBox(height: 4),
                                      if (item.isText)
                                        SelectableText(item.text!,
                                            style: const TextStyle(
                                                color: _muted, height: 1.4))
                                      else ...[
                                        Text(_bytes(item.bytes),
                                            style: const TextStyle(
                                                color: _muted, fontSize: 12)),
                                        const SizedBox(height: 4),
                                        SelectableText(item.path,
                                            style: const TextStyle(
                                                color: Colors.white38,
                                                fontSize: 11)),
                                      ],
                                    ],
                                  ),
                                ),
                                if (item.isText)
                                  IconButton(
                                    tooltip: 'Скопировать текст',
                                    onPressed: () async {
                                      await Clipboard.setData(
                                          ClipboardData(text: item.text!));
                                    },
                                    icon: const Icon(Icons.copy_rounded,
                                        color: _muted, size: 18),
                                  ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key});

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Сканировать QR-код')),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: (capture) {
              if (_done) return;
              final values = capture.barcodes
                  .map((barcode) => barcode.rawValue)
                  .whereType<String>()
                  .toList();
              final value = values.isEmpty ? null : values.first;
              if (value == null || !value.startsWith('filemost://')) return;
              _done = true;
              Navigator.of(context).pop(value);
            },
          ),
          Center(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                border: Border.all(color: _green, width: 3),
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 30,
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Text('Наведи камеру на QR-код FileMost',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({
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
            color: _green.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Icon(icon, color: _green, size: 25),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 23, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(subtitle,
                  style: const TextStyle(
                      color: _muted, fontSize: 13, height: 1.4)),
            ],
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(subtitle,
                style: const TextStyle(
                    color: _muted, fontSize: 12, height: 1.4)),
            const SizedBox(height: 15),
            child,
          ],
        ),
      ),
    );
  }
}

String _bytes(int value) {
  if (value < 1024) return value.toString() + ' Б';
  if (value < 1024 * 1024) {
    return (value / 1024).toStringAsFixed(1) + ' КБ';
  }
  if (value < 1024 * 1024 * 1024) {
    return (value / (1024 * 1024)).toStringAsFixed(1) + ' МБ';
  }
  return (value / (1024 * 1024 * 1024)).toStringAsFixed(2) + ' ГБ';
}
