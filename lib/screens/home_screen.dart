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

  String _selectedPortMode = 'auto'; // auto | 80 | 443
  bool _isChecking = false;
  bool? _isReachable;
  String _statusText = 'جاهز للفحص';
  String _lastCheck = 'لم يتم الفحص بعد';

  final List<String> _commonGateways = const [
    '192.168.1.1',
    '192.168.0.1',
    '192.168.8.1',
    '192.168.100.1',
    '10.0.0.1',
  ];

  final List<_AlertEntry> _alerts = [
    _AlertEntry(
      title: 'تم تحديث الشاشة',
      subtitle: 'يدعم فحص المنافذ 80 و443 واكتشاف البوابة الشائعة',
      time: 'الآن',
      ok: true,
    ),
  ];

  @override
  void dispose() {
    _gatewayController.dispose();
    super.dispose();
  }

  List<int> _portsToCheck() {
    if (_selectedPortMode == '80') return [80];
    if (_selectedPortMode == '443') return [443];
    return [80, 443];
  }

  Future<(bool ok, int? port, String detail)> _probeHost(
    String host,
    List<int> ports,
  ) async {
    String lastError = 'تعذر الوصول إلى البوابة';
    for (final port in ports) {
      try {
        final socket = await Socket.connect(
          host,
          port,
          timeout: const Duration(seconds: 2),
        );
        socket.destroy();
        return (true, port, 'الراوتر يستجيب على المنفذ $port');
      } on SocketException catch (e) {
        lastError = 'المنفذ $port: ${e.message}';
      } on TimeoutException {
        lastError = 'المنفذ $port: انتهت المهلة';
      } catch (e) {
        lastError = 'المنفذ $port: $e';
      }
    }
    return (false, null, lastError);
  }

  Future<void> _detectGateway() async {
    if (_isChecking) return;
    final ports = _portsToCheck();

    setState(() {
      _isChecking = true;
      _statusText = 'جارٍ اكتشاف البوابة...';
    });

    final current = _gatewayController.text.trim();
    final candidates = <String>[
      if (current.isNotEmpty) current,
      ..._commonGateways.where((ip) => ip != current),
    ];

    String? foundHost;
    int? foundPort;

    for (final ip in candidates) {
      final result = await _probeHost(ip, ports);
      if (result.$1) {
        foundHost = ip;
        foundPort = result.$2;
        break;
      }
    }

    final now = TimeOfDay.now();
    final formattedTime =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    if (!mounted) return;
    setState(() {
      _isChecking = false;
      _lastCheck = formattedTime;
      if (foundHost != null) {
        _gatewayController.text = foundHost;
        _isReachable = true;
        _statusText = 'تم اكتشاف البوابة ($foundHost)';
        _alerts.insert(
          0,
          _AlertEntry(
            title: 'اكتشاف ناجح ($foundHost)',
            subtitle: 'الاستجابة على المنفذ ${foundPort ?? 80}',
            time: formattedTime,
            ok: true,
          ),
        );
      } else {
        _isReachable = false;
        _statusText = 'لم يتم العثور على بوابة مستجيبة';
        _alerts.insert(
          0,
          _AlertEntry(
            title: 'فشل الاكتشاف التلقائي',
            subtitle: 'تحقق من اتصال Wi-Fi أو أدخل IP يدوياً',
            time: formattedTime,
            ok: false,
          ),
        );
      }
      if (_alerts.length > 30) _alerts.removeLast();
    });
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

    final ports = _portsToCheck();

    setState(() {
      _isChecking = true;
      _statusText = 'جارٍ فحص $host...';
    });

    final result = await _probeHost(host, ports);
    final now = TimeOfDay.now();
    final formattedTime =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    if (!mounted) return;
    setState(() {
      _isChecking = false;
      _isReachable = result.$1;
      _statusText = result.$1 ? 'البوابة متاحة' : 'البوابة غير متاحة';
      _lastCheck = formattedTime;
      _alerts.insert(
        0,
        _AlertEntry(
          title: result.$1
              ? 'اتصال مستقر ($host)'
              : 'تنبيه انقطاع ($host)',
          subtitle: result.$3,
          time: formattedTime,
          ok: result.$1,
        ),
      );
      if (_alerts.length > 30) _alerts.removeLast();
    });
  }

  void _clearAlerts() {
    setState(() {
      _alerts.clear();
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
        actions: [
          IconButton(
            tooltip: 'مسح السجل',
            onPressed: _alerts.isEmpty ? null : _clearAlerts,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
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
                  DropdownButtonFormField<String>(
                    value: _selectedPortMode,
                    decoration: const InputDecoration(
                      labelText: 'منفذ الفحص',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.settings_ethernet),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'auto',
                        child: Text('تلقائي (80 ثم 443)'),
                      ),
                      DropdownMenuItem(
                        value: '80',
                        child: Text('HTTP (80)'),
                      ),
                      DropdownMenuItem(
                        value: '443',
                        child: Text('HTTPS (443)'),
                      ),
                    ],
                    onChanged: _isChecking
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _selectedPortMode = value);
                            }
                          },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _isChecking ? null : _checkGateway,
                          icon: _isChecking
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.refresh),
                          label: Text(_isChecking ? 'جاري الفحص...' : 'فحص الآن'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _isChecking ? null : _detectGateway,
                        icon: const Icon(Icons.radar),
                        label: const Text('اكتشاف'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'سجل التنبيهات',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              if (_alerts.isNotEmpty)
                TextButton(
                  onPressed: _clearAlerts,
                  child: const Text('مسح الكل'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_alerts.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.notifications_none),
                title: Text('السجل فارغ'),
                subtitle: Text('اضغط "فحص الآن" أو "اكتشاف" لإضافة سجل جديد'),
              ),
            )
          else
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
