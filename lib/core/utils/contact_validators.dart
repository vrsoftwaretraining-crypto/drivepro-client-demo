// Developed by @Ramana Code Softwares

/// Contact validation rules used throughout DrivePro.
///
/// India mobile formats accepted:
///   +91XXXXXXXXXX
///   0XXXXXXXXXX
///   XXXXXXXXXX
/// where the 10-digit Indian mobile part starts with 6, 7, 8 or 9.
class ContactValidators {
  ContactValidators._();

  static final RegExp _indiaMobile = RegExp(
    r'^(?:\+91[6-9]\d{9}|0[6-9]\d{9}|[6-9]\d{9})$',
  );

  static final RegExp _email = RegExp(
    r"^[A-Za-z0-9.!#\$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$",
  );

  static String normalizePhone(String value) => value.trim();

  static bool isValidIndiaMobile(String value) =>
      _indiaMobile.hasMatch(normalizePhone(value));

  static String? validateIndiaMobile(String? value, {bool required = true}) {
    final v = normalizePhone(value ?? '');
    if (v.isEmpty) return required ? 'Mobile number is required.' : null;
    return isValidIndiaMobile(v)
        ? null
        : 'Enter a valid Indian mobile number: +91XXXXXXXXXX, 0XXXXXXXXXX or XXXXXXXXXX.';
  }

  static bool isValidEmail(String value) => _email.hasMatch(value.trim());

  static String? validateEmail(String? value, {bool required = true}) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return required ? 'Email is required.' : null;
    return isValidEmail(v) ? null : 'Enter a valid email address.';
  }
}
