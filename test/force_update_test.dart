import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/core/services/force_update_service.dart';

void main() {
  test('version comparison', () {
    int c(String a, String b) => ForceUpdateService.compareVersions(a, b).sign;
    expect(c('2.3.12', '2.3.13'), -1);
    expect(c('2.3.13', '2.3.12'), 1);
    expect(c('2.3.9', '2.3.10'), -1); // numeric, not text
    expect(c('2.3.12+76', '2.3.12'), 0);
    expect(c('2.4', '2.3.99'), 1);
    expect(c('2.3', '2.3.0'), 0);
  });
}
