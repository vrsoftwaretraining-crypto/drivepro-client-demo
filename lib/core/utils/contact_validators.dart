// Developed by @Ramana Code Softwares

/// Contact validation rules for the UK driving-school deployment.
/// UK mobile numbers are accepted as 07XXXXXXXXX, +447XXXXXXXXX,
/// or 00447XXXXXXXXX. Spaces and hyphens are ignored.
class ContactValidators {
  ContactValidators._();

  static final RegExp _ukMobile = RegExp(r'^(?:\+447[1-9]|00447[1-9]|07[1-9])\d{8}$');
  static final RegExp _email = RegExp(
    r"^[A-Za-z0-9.!#\$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$",
  );

  static String normalizePhone(String value) => value.trim().replaceAll(RegExp(r'[\s()-]'), '');

  static bool isValidUkMobile(String value) => _ukMobile.hasMatch(normalizePhone(value));

  static String? validateUkMobile(String? value, {bool required = true}) {
    final v = normalizePhone(value ?? '');
    if (v.isEmpty) return required ? 'Mobile number is required.' : null;
    return isValidUkMobile(v)
        ? null
        : 'Enter a valid UK mobile number, e.g. 07123 456789 or +44 7123 456789.';
  }


  static bool isValidEmail(String value) => _email.hasMatch(value.trim());

  static String? validateEmail(String? value, {bool required = true}) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return required ? 'Email is required.' : null;
    return isValidEmail(v) ? null : 'Enter a valid email address.';
  }
}
