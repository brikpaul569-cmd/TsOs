/// Roles de usuario — espejo exacto de `UserRole` en NestJS.
enum UserRole {
  user('USER'),
  driver('DRIVER'),
  admin('ADMIN');

  final String value;
  const UserRole(this.value);

  /// Parsea el string del backend al enum Dart.
  static UserRole fromString(String raw) {
    return UserRole.values.firstWhere(
      (e) => e.value == raw.toUpperCase(),
      orElse: () => UserRole.user,
    );
  }
}
