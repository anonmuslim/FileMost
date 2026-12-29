import 'package:flutter/material.dart';

void main() {
  runApp(const FileMostApp());
}

class FileMostApp extends StatelessWidget {
  const FileMostApp({super.key});

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF65D995);
    return MaterialApp(
      title: 'FileMost',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF101510),
        cardTheme: CardThemeData(
          color: const Color(0xFF1A211C),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: Color(0xFF2C3A30)),
          ),
        ),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  void _openTransfer(BuildContext context, TransferMode mode) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TransferPage(mode: mode),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 28),
                Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(17),
                      ),
                      child: Icon(Icons.swap_horiz_rounded,
                          color: colors.primary, size: 32),
                    ),
                    const SizedBox(width: 14),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('FileMost',
                            style: TextStyle(
                                fontSize: 27, fontWeight: FontWeight.w800)),
                        Text('Файлы без границ',
                            style: TextStyle(color: Colors.white60)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 42),
                const Text(
                  'Передавай файлы\nмежду устройствами',
                  style: TextStyle(
                    fontSize: 34,
                    height: 1.12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Фото, видео, документы и текст. Наша цель — '
                  'передача даже тогда, когда устройства находятся '
                  'в разных сетях.',
                  style: TextStyle(
                      color: Colors.white70, fontSize: 15, height: 1.5),
                ),
                const SizedBox(height: 28),
                _ActionCard(
                  icon: Icons.upload_rounded,
                  title: 'Отправить',
                  subtitle: 'Выбрать файлы и подключить устройство',
                  onTap: () => _openTransfer(context, TransferMode.send),
                ),
                const SizedBox(height: 14),
                _ActionCard(
                  icon: Icons.download_rounded,
                  title: 'Получить',
                  subtitle: 'Подключиться к отправителю',
                  onTap: () => _openTransfer(context, TransferMode.receive),
                ),
                const SizedBox(height: 24),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.public_rounded, color: colors.primary),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Передача через интернет',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700)),
                              SizedBox(height: 5),
                              Text(
                                'Подключение между разными сетями — '
                                'главная задача FileMost. Сейчас готовится '
                                'основа приложения.',
                                style: TextStyle(
                                    color: Colors.white60, height: 1.4),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 30),
                const Center(
                  child: Text('FILEMOST  •  EARLY DEVELOPMENT',
                      style: TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                          letterSpacing: 1.2)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum TransferMode { send, receive }

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: colors.primary, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(subtitle,
                        style: const TextStyle(
                            color: Colors.white60, fontSize: 13)),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded,
                  size: 17, color: Colors.white54),
            ],
          ),
        ),
      ),
    );
  }
}

class TransferPage extends StatelessWidget {
  const TransferPage({super.key, required this.mode});

  final TransferMode mode;

  @override
  Widget build(BuildContext context) {
    final sending = mode == TransferMode.send;
    return Scaffold(
      appBar: AppBar(title: Text(sending ? 'Отправка' : 'Получение')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  sending ? Icons.upload_file_rounded : Icons.phonelink_rounded,
                  size: 64,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 22),
                Text(
                  sending ? 'Отправить файлы' : 'Получить файлы',
                  style: const TextStyle(
                      fontSize: 25, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Этот экран — начальная заготовка. Выбор файлов, '
                  'код подключения и передача через WebRTC будут '
                  'добавлены следующими этапами.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, height: 1.5),
                ),
                const SizedBox(height: 26),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: const Text('Назад'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
