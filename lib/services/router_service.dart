import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../models/device_item.dart';

class RouterConfig {
  final String host;
  final String username;
  final String password;
  final int intervalSeconds;
  final bool demoMode;

  RouterConfig({
    required this.host,
    required this.username,
    required this.password,
    required this.intervalSeconds,
    required this.demoMode,
  });
}

class RouterService {
  static const _storage = FlutterSecureStorage();
  final http.Client _client = http.Client();
  String _cookie = '';

  Future<void> saveConfig(RouterConfig cfg) async {
    await _storage.write(key: 'router_host', value: cfg.host.trim());
    await _storage.write(key: 'router_user', value: cfg.username.trim());
    await _storage.write(key: 'router_pass', value: cfg.password);
    await _storage.write(
      key: 'router_interval',
      value: cfg.intervalSeconds.toString(),
    );
    await _storage.write(key: 'router_demo', value: cfg.demoMode.toString());
  }

  Future<RouterConfig> loadConfig() async {
    final host = await _storage.read(key: 'router_host') ?? '192.168.1.1';
    final user = await _storage.read(key: 'router_user') ?? 'guest';
    final pass = await _storage.read(key: 'router_pass') ?? '';
    final interval =
        int.tryParse(await _storage.read(key: 'router_interval') ?? '30') ??
            30;
    final demo = (await _storage.read(key: 'router_demo')) == 'true';

    return RouterConfig(
      host: host,
      username: user,
      password: pass,
      intervalSeconds: interval,
      demoMode: demo,
    );
  }

  Uri _buildUri(String host, String path) {
    final clean = host.replaceFirst(RegExp(r'^https?://'), '').replaceAll(
          RegExp(r'/+$'),
          '',
        );
    return Uri.parse('http://$clean$path');
  }

  Future<List<DeviceItem>> fetchConnectedDevices(RouterConfig cfg) async {
    if (cfg.demoMode) {
      await Future.delayed(const Duration(milliseconds: 400));
      final nowSec = DateTime.now().second;
      final list = <DeviceItem>[
        DeviceItem(name: 'Galaxy-A05s', ip: '192.168.1.10', mac: 'AA:BB:CC:11:22:01'),
        DeviceItem(name: 'Laptop-Win', ip: '192.168.1.15', mac: 'AA:BB:CC:11:22:02'),
      ];
      if (nowSec % 2 == 0) {
        list.add(
          DeviceItem(
            name: 'هاتف جديد',
            ip: '192.168.1.44',
            mac: 'AA:BB:CC:11:22:99',
          ),
        );
      }
      return list;
    }

    try {
      final loginRes = await _client.post(
        _buildUri(cfg.host, '/login.cgi'),
        body: {
          'username': cfg.username,
          'password': cfg.password,
        },
      ).timeout(const Duration(seconds: 6));

      final setCookie = loginRes.headers['set-cookie'];
      if (setCookie != null && setCookie.isNotEmpty) {
        _cookie = setCookie.split(';').first;
      }
    } catch (_) {}

    final candidatePaths = [
      '/cgi-bin/luci',
      '/wificlient.json',
      '/dhcp_clients.json',
      '/arp.htm',
    ];

    for (final path in candidatePaths) {
      try {
        final res = await _client.get(
          _buildUri(cfg.host, path),
          headers: _cookie.isNotEmpty ? {'Cookie': _cookie} : {},
        ).timeout(const Duration(seconds: 6));

        if (res.statusCode == 200 && res.body.trim().isNotEmpty) {
          final parsed = _tryParseDevices(res.body);
          if (parsed.isNotEmpty) return parsed;
        }
      } catch (_) {}
    }

    throw Exception(
      'تعذر قراءة جدول المتصلين تلقائياً من Netis N3D. فعّل "وضع التجربة" أو زوّدني بمسار الطلب من المتصفح.',
    );
  }

  List<DeviceItem> _tryParseDevices(String body) {
    final devices = <DeviceItem>[];
    final macRegex = RegExp(r'([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}');
    final ipRegex = RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b');

    try {
      final decoded = jsonDecode(body);
      final rawText = decoded.toString();
      final macs = macRegex.allMatches(rawText).map((m) => m.group(0)!).toSet();
      final ips = ipRegex.allMatches(rawText).map((m) => m.group(0)!).toList();
      var i = 0;
      for (final mac in macs) {
        devices.add(
          DeviceItem(
            name: 'جهاز ${i + 1}',
            ip: i < ips.length ? ips[i] : '-',
            mac: mac.toUpperCase(),
          ),
        );
        i++;
      }
      if (devices.isNotEmpty) return devices;
    } catch (_) {}

    final macMatches = macRegex.allMatches(body).map((m) => m.group(0)!).toSet();
    var idx = 0;
    for (final mac in macMatches) {
      devices.add(
        DeviceItem(
          name: 'جهاز ${idx + 1}',
          ip: '-',
          mac: mac.toUpperCase(),
        ),
      );
      idx++;
    }
    return devices;
  }
}
