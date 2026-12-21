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
  final TextEditingController _customPortController =
      TextEditingController(text: '8080');

  String _selectedPortMode = 'auto';
  bool _isChecking = false;
  bool? _isReachable;
  String _statusText = 'Ready';
  String _lastCheck = 'Never';

  final List<String> _commonGateways = const [
    '192.168.1.1',
    '192.168.0.1',
    '192.168.8.1',
    '192.168.100.1',
    '10.0.0.1',
  ];

  final List<_AlertEntry> _alerts = [
    _AlertEntry(
      title: 'Netis Guard Ready',
      subtitle: 'TCP Socket + HTTP/HTTPS + Custom Port',
      time: 'Now',
      ok: true,
    ),
  ];

  @override
  void dispose() {
    _gatewayController.dispose();
    _customPortController.dispose();
    super.dispose();
  }

  List<int> _portsToCheck() {
    if (_selectedPortMode == '80') return [80];
    if (_selectedPortMode == '443') return [443];
    if (_selectedPortMode == 'custom') {
      final parsed = int.tryParse(_customPortController.text.trim());
      if (parsed != null && parsed > 0 && parsed <= 65535) return [parsed];
      return [80, 443];
    }
    final custom = int.tryParse(_customPortController.text.trim());
    return [
      80,
      443,
      if (custom != null &&
          custom > 0 &&
          custom <= 65535 &&
          custom != 80 &&
          custom != 443)
        custom,
    ];
  }

  Future<(bool ok, int? port, String detail)> _probeHost(
    String host,
    List<int> ports,
  ) async {
    String lastError = 'Unreachable';

    for (final port in ports) {
      try {
        final socket = await Socket.connect(
          host,
          port,
          timeout: const Duration(seconds: 2),
        );
        socket.destroy();
        return (true, port, 'TCP OK ($port)');
      } on SocketException catch (e) {
        lastError = 'TCP:$port -> ${e.message}';
      } on TimeoutException {
        lastError = 'TCP:$port -> timeout';
      } catch (e) {
        lastError = 'TCP:$port -> $e';
      }

      final scheme = port == 443 ? 'https' : 'http';
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 2)
        ..badCertificateCallback = (_, __, ___) => true;
      try {
        final uri = Uri.parse('$scheme://$host:$port/');
        final req = await client.getUrl(uri);
        final resp = await req.close().timeout(const Duration(seconds: 2));
        await resp.drain<void>();
        client.close(force: true);
        return (true, port, '${scheme.toUpperCase()} ${resp.statusCode} ($port)');
      } catch (e) {
        client.close(force: true);
        lastError = '$scheme:$port -> $e';
      }
    }

    return (false, null, lastError);
  }

  Future<void> _detectGateway() async {
    if (_isChecking) return;
    final ports = _portsToCheck();

    setState(() {
      _isChecking = true;
      _statusText = 'Detecting...';
    });

    final current = _gatewayController.text.trim();
    final candidates = <String>[
      if (current.isNotEmpty) current,
      ..._commonGateways.where((ip) => ip != current),
    ];

    String? foundHost;
    int? foundPort;
    String foundDetail = '';

    for (final ip in candidates) {
      final result = await _probeHost(ip, ports);
      if (result.$1) {
        foundHost = ip;
        foundPort = result.$2;
        foundDetail = result.$3;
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
        _statusText = 'Gateway Found ($foundHost)';
        _alerts.insert(
          0,
          _AlertEntry(
            title: 'Found ($foundHost:$foundPort)',
            subtitle: foundDetail,
            time: formattedTime,
            ok: true,
          ),
        );
      } else {
        _isReachable = false;
        _statusText = 'No Gateway Found';
        _alerts.insert(
          0,
          _AlertEntry(
            title: 'Auto-detect Failed',
            subtitle: 'Check Wi-Fi or enter Gateway IP',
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
        _statusText = 'Invalid IP';
        _isReachable = false;
      });
      return;
    }

    final ports = _portsToCheck();

    setState(() {
      _isChecking = true;
      _statusText = 'Checking $host...';
    });

    final result = await _probeHost(host, ports);
    final now = TimeOfDay.now();
    final formattedTime =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    if (!mounted) return;
    setState(() {
      _isChecking = false;
      _isReachable = result.$1;
      _statusText = result.$1 ? 'Gateway Online' : 'Gateway Offline';
      _lastCheck = formattedTime;
      _alerts.insert(
        0,
        _AlertEntry(
          title: result.$1 ? 'Online ($host)' : 'Offline ($host)',
          subtitle: result.$3,
          time: formattedTime,
          ok: result.$1,
        ),
      );
      if (_alerts.length > 30) _alerts.removeLast();
    });
  }

  void _clearAlerts() => setState(() => _alerts.clear());

  @override
  Widget build(BuildContext context) {
    final Color statusColor = _isReachable == null
        ? Colors.blueGrey
        : (_isReachable! ? Colors.green : Colors.red);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Netis Guard'),
          centerTitle: true,
          actions: [
            IconButton(
              tooltip: 'Clear Logs',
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
                              Text('Last Check: $_lastCheck'),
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
                        labelText: 'Gateway IP',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.lan),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _selectedPortMode,
                      decoration: const InputDecoration(
                        labelText: 'Port Mode',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.settings_ethernet),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'auto', child: Text('Auto (80/443/Custom)')),
                        DropdownMenuItem(value: '80', child: Text('HTTP (80)')),
                        DropdownMenuItem(value: '443', child: Text('HTTPS (443)')),
                        DropdownMenuItem(value: 'custom', child: Text('Custom')),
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
                    TextField(
                      controller: _customPortController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Custom Port (8080 / 8443)',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.tune),
                      ),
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
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.refresh),
                            label: Text(_isChecking ? '...' : 'Check Now'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: _isChecking ? null : _detectGateway,
                          icon: const Icon(Icons.radar),
                          label: const Text('Detect'),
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
                  'Alerts Log',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                if (_alerts.isNotEmpty)
                  TextButton(
                    onPressed: _clearAlerts,
                    child: const Text('Clear All'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_alerts.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.notifications_none),
                  title: Text('Log is empty'),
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
