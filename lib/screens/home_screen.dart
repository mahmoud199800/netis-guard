import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _gatewayController =
      TextEditingController(text: '192.168.1.1');

  bool _isChecking = false;
  bool? _isReachable;
  String _statusText = 'جاهز للفحص';
  String _lastCheck = 'لم يتم الفحص بعد';
  final List<_AlertEntry> _alerts = [
    _AlertEntry(
      title: 'تم تشغيل النسخة الأولية',
      subtitle: 'بانتظار أول فحص للبوابة الافتراضية',
      time: 'الآن',
      ok: true,
    ),
  ];

  @override
  void dispose() {
    _gatewayController.dispose();
    super.dispose();
  }

  Future<void> _checkGateway() async {
    final host = _gatewayController.text.trim();
    if (host.isEmpty) {
      setState(() {
        _statusText = 'أدخل عنوان IP صحيحاً';
        _isReachable = false;
      });
      return;
    }

    setState(() {
      _isChecking = true;
      _statusText = 'جارٍ فحص $host...';
    });

    bool reachable = false;
    String detail = 'تعذر الوصول إلى المنفذ 80';

    try {
      final socket = await Socket.connect(
        host,
        80,
        timeout: const Duration(seconds: 3),
      );
      socket.destroy();
      reachable = true;
      detail = 'الراوتر يستجيب على المنفذ 80';
    } on SocketException catch (e) {
      detail = 'فشل الاتصال: ${e.message}';
    } on TimeoutException {
      detail = 'انتهت مهلة الفحص (3 ثوانٍ)';
    } catch (e) {
      detail = 'خطأ غير متوقع: $e';
    }

    final now = TimeOfDay.now();
    final formattedTime =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    if (!mounted) return;
    setState(() {
      _isChecking = false;
      _isReachable = reachable;
      _statusText = reachable ? 'البوابة متاحة' : 'البوابة غير متاحة';
      _lastCheck = formattedTime;
      _alerts.insert(
        0,
        _AlertEntry(
          title: reachable ? 'اتصال مستقر ($host)' : 'تنبيه انقطاع ($host)',
          subtitle: detail,
          time: formattedTime,
          ok: reachable,
        ),
      );
      if (_alerts.length > 20) {
        _alerts.removeLast();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final Color statusColor = _isReachable == null
        ? Colors.blueGrey
        : (_isReachable! ? Colors.green : Colors.red);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Netis Guard'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.router, color: statusColor, size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _statusText,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            Text('آخر فحص: $_lastCheck'),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _gatewayController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'عنوان الراوتر / البوابة (Gateway IP)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.lan),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isChecking ? null : _checkGateway,
                      icon: _isChecking
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                      label: Text(_isChecking ? 'جاري الفحص...' : 'فحص الآن'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'سجل التنبيهات',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ..._alerts.map(
            (item) => Card(
              child: ListTile(
                leading: Icon(
                  item.ok ? Icons.check_circle : Icons.warning_amber_rounded,
                  color: item.ok ? Colors.green : Colors.orange,
                ),
                title: Text(item.title),
                subtitle: Text(item.subtitle),
                trailing: Text(item.time),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertEntry {
  final String title;
  final String subtitle;
  final String time;
  final bool ok;

  const _AlertEntry({
    required this.title,
    required this.subtitle,
    required this.time,
    required this.ok,
  });
}
