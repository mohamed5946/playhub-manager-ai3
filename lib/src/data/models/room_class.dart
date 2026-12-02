/// صفة الغرفة — عادية أو VIP.
enum RoomClass {
  standard('عادية'),
  vip('VIP');

  const RoomClass(this.label);

  final String label;

  static RoomClass fromName(String value) => RoomClass.values.firstWhere(
        (item) => item.name == value,
        orElse: () => RoomClass.standard,
      );
}
