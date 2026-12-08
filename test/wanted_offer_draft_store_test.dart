import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yelloved_mobile/wanted_board/wanted_offer_draft_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Offer draft preserves text and photo per account and post', () async {
    const store = WantedOfferDraftStore();
    final key = store.key(ownerId: '1', wantedPostId: 'post-1');
    final otherKey = store.key(ownerId: '2', wantedPostId: 'post-1');
    await store.write(
      key,
      WantedOfferDraft(
        price: '150000',
        message: 'Good condition',
        photoName: 'item.png',
        photoBytes: Uint8List.fromList([1, 2, 3]),
      ),
    );

    final restored = await store.read(key);
    expect(restored?.price, '150000');
    expect(restored?.message, 'Good condition');
    expect(restored?.photoName, 'item.png');
    expect(restored?.photoBytes, [1, 2, 3]);
    expect(await store.read(otherKey), isNull);

    await store.delete(key);
    expect(await store.read(key), isNull);
  });
}
