import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bd_train_tracker/shared/providers.dart';

void main() {
  test('favourites toggle and persist', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    ProviderContainer make() =>
        ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);

    final a = make();
    expect(a.read(favouritesProvider), isEmpty);
    a.read(favouritesProvider.notifier).toggle('701');
    a.read(favouritesProvider.notifier).toggle('715');
    a.read(favouritesProvider.notifier).toggle('715');
    expect(a.read(favouritesProvider), {'701'});

    final b = make(); // new session reads what was saved
    expect(b.read(favouritesProvider), {'701'});
  });
}
