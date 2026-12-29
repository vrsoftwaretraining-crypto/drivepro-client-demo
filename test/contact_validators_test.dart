import 'package:flutter_test/flutter_test.dart';
import 'package:drivepro/core/utils/contact_validators.dart';

void main() {
  group('UK mobile validation', () {
    test('accepts UK national mobile format', () {
      expect(ContactValidators.validateUkMobile('07123 456789'), isNull);
    });

    test('accepts UK international mobile format', () {
      expect(ContactValidators.validateUkMobile('+44 7123 456789'), isNull);
      expect(ContactValidators.validateUkMobile('0044 7123 456789'), isNull);
    });

    test('rejects India-only mobile format', () {
      expect(ContactValidators.validateUkMobile('+91 98765 43210'), isNotNull);
    });

    test('allows an empty optional phone field', () {
      expect(ContactValidators.validateUkMobile('', required: false), isNull);
    });
  });
}
