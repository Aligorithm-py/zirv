import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:become/local_store.dart';

void main() {
  test('LocalStore planı kaydedip geri yükler', () async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    LocalStore.savePlan({'short_term_title_tr': 'Test hedefi'});
    expect(LocalStore.loadPlan()?['short_term_title_tr'], 'Test hedefi');
  });
}
