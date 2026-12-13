import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/features/parser/phone_match.dart';

void main() {
  test('sameSubscriber matches E.164 vs local Ethiopian formats', () {
    expect(
      PhoneMatch.sameSubscriber('+251911223344', '0911223344'),
      isTrue,
    );
    expect(
      PhoneMatch.sameSubscriber('+251911223344', '911223344'),
      isTrue,
    );
    expect(
      PhoneMatch.sameSubscriber('+251911223344', '+251922000000'),
      isFalse,
    );
  });

  test('lastDigits returns subscriber tail', () {
    expect(PhoneMatch.lastDigits('+251911223344'), '911223344');
    expect(PhoneMatch.lastDigits('0911'), '0911');
    expect(PhoneMatch.lastDigits('abc'), isNull);
  });
}
