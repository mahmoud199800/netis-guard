class DeviceItem {
  final String name;
  final String ip;
  final String mac;
  final bool isNew;

  DeviceItem({
    required this.name,
    required this.ip,
    required this.mac,
    this.isNew = false,
  });

  DeviceItem copyWith({bool? isNew}) {
    return DeviceItem(
      name: name,
      ip: ip,
      mac: mac,
      isNew: isNew ?? this.isNew,
    );
  }
}
