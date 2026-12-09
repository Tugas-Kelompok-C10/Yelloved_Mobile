import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yelloved_mobile/account_profile/account_api.dart';
import 'package:yelloved_mobile/account_profile/account_models.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/services/api_service.dart';

const base = 'https://example.test';

http.Response json(Object? data, [int code = 200]) => http.Response.bytes(
  data == null ? const [] : utf8.encode(jsonEncode(data)),
  code,
  headers: {'content-type': 'application/json'},
);

AppSession signedIn() =>
    AppSession()..signIn(token: 'abc123', usesTokenAuth: true);

void main() {
  late List<http.Request> requests;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  AccountApi apiFor(
    AppSession session,
    http.Response Function(http.Request request) handler,
  ) {
    requests = [];
    return AccountApi(
      session: session,
      baseUrl: base,
      client: MockClient((request) async {
        requests.add(request);
        return handler(request);
      }),
    );
  }

  test(
    'login uses the existing Django JSON route and stores its token',
    () async {
      final session = AppSession();
      final api = apiFor(session, (request) {
        if (request.url.path.endsWith('/login/')) {
          return json({
            'success': true,
            'token': 'k1',
            'user': {'username': 'adib'},
          });
        }
        return json({'id': 1, 'name': 'Adib', 'username': 'adib'});
      });

      await api.login(username: ' adib ', password: 'secret123');
      final profile = await api.getProfile();

      expect(jsonDecode(requests.first.body), {
        'username': 'adib',
        'password': 'secret123',
      });
      expect(requests.first.url.path, '/account/api/login/');
      expect(requests.last.headers['Authorization'], 'Token k1');
      expect(await ApiService.getToken(), 'k1');
      expect(profile['name'], 'Adib');
      expect(session.profile?['username'], 'adib');
    },
  );

  test('logout revokes the token through Wanted API', () async {
    final session = AppSession();
    final api = apiFor(session, (_) => json(null, 204));
    await ApiService.saveToken('k1');
    session.signIn(token: 'k1', usesTokenAuth: true);

    await api.logout();

    expect(requests.single.url.path, '/wanted-post/api/auth/logout/');
    expect(requests.single.headers['Authorization'], 'Token k1');
    expect(session.isAuthenticated, isFalse);
    expect(await ApiService.getToken(), isNull);
  });

  test('updateProfile PATCHes only given fields with ISO date', () async {
    final api = apiFor(signedIn(), (_) => json({'name': 'Adib'}));

    await api.updateProfile(
      name: ' Adib Islami ',
      username: ' adib ',
      email: ' adib@example.com ',
      phoneNumber: '0812',
      dateOfBirth: DateTime(2004, 3, 7),
    );

    final request = requests.single;
    expect(request.method, 'PATCH');
    expect(request.url.path, '/account/api/mobile/profile/');
    expect(jsonDecode(request.body), {
      'first_name': 'Adib Islami',
      'username': 'adib',
      'email': 'adib@example.com',
      'phone_number': '0812',
      'date_of_birth': '2004-03-07',
    });
  });

  test('clearDateOfBirth sends an explicit null', () async {
    final api = apiFor(signedIn(), (_) => json({}));
    await api.updateProfile(clearDateOfBirth: true);
    expect(jsonDecode(requests.single.body), {'date_of_birth': null});
  });

  test('address CRUD hits the account endpoints', () async {
    final address = {
      'id': 4,
      'label': 'Kos',
      'recipient_name': 'Adib',
      'phone_number': '0812',
      'street_address': 'Jl. Margonda',
      'city': 'Depok',
      'province': 'Jawa Barat',
      'postal_code': '16424',
      'is_default': true,
    };
    final api = apiFor(signedIn(), (request) {
      return switch (request.method) {
        'GET' => json({
          'results': [address],
        }),
        'DELETE' => json({'deleted': true}),
        _ => json(address, request.method == 'POST' ? 201 : 200),
      };
    });

    final list = await api.listAddresses();
    expect(list.single.label, 'Kos');
    expect(list.single.isDefault, isTrue);
    expect(list.single.summary, 'Jl. Margonda, Depok, Jawa Barat, 16424');

    await api.createAddress(Address.fromJson(address));
    await api.updateAddress(4, Address.fromJson(address));
    await api.setDefaultAddress(4);
    await api.deleteAddress(4);

    expect(requests.map((r) => '${r.method} ${r.url.path}').toList(), [
      'GET /account/api/mobile/addresses/',
      'POST /account/api/mobile/addresses/',
      'PATCH /account/api/mobile/addresses/4/',
      'POST /account/api/mobile/addresses/4/default/',
      'DELETE /account/api/mobile/addresses/4/',
    ]);
    expect(jsonDecode(requests[1].body)['recipient_name'], 'Adib');
  });

  test('payment method update sends only the changed fields', () async {
    final api = apiFor(
      signedIn(),
      (_) => json({
        'id': 2,
        'method_type': 'e_wallet',
        'provider': 'GoPay',
        'account_name': 'Adib',
        'account_identifier': '•••• 7890',
        'is_default': true,
      }),
    );

    final method = await api.updatePaymentMethod(2, {'is_default': true});

    expect(requests.single.url.path, '/account/api/mobile/payment-methods/2/');
    expect(jsonDecode(requests.single.body), {'is_default': true});
    expect(method.typeLabel, 'E-wallet');
  });

  test('change password uses Django PasswordChangeForm field names', () async {
    final session = signedIn();
    await ApiService.saveToken('abc123');
    final api = apiFor(session, (_) => json({'message': 'ok'}));
    await api.changePassword(
      oldPassword: 'old',
      newPassword: 'newpass123',
      confirmPassword: 'newpass123',
    );
    expect(jsonDecode(requests.single.body), {
      'old_password': 'old',
      'new_password1': 'newpass123',
      'new_password2': 'newpass123',
    });
    expect(requests.single.url.path, AccountApi.changePasswordPath);
    expect(session.isAuthenticated, isFalse);
    expect(await ApiService.getToken(), isNull);
  });

  test('legacy {"errors": {...}} responses become readable messages', () async {
    final api = apiFor(
      signedIn(),
      (_) => json({
        'errors': {
          'old_password': ['Your old password was entered incorrectly.'],
          'new_password2': ['The two password fields didn’t match.'],
        },
      }, 400),
    );

    await expectLater(
      api.changePassword(
        oldPassword: 'x',
        newPassword: 'y',
        confirmPassword: 'z',
      ),
      throwsA(
        isA<AccountApiException>().having(
          (e) => e.message,
          'message',
          'Old password: Your old password was entered incorrectly.\n'
              'New password: The two password fields didn’t match.',
        ),
      ),
    );
  });

  test('a 401 on an authenticated call signs the user out', () async {
    final session = signedIn();
    final api = apiFor(session, (_) => json({'detail': 'Invalid token.'}, 401));

    await expectLater(api.getProfile(), throwsA(isA<AccountApiException>()));
    expect(session.isAuthenticated, isFalse);
  });

  test('photo upload is multipart and keeps existing profile fields', () async {
    final session = signedIn()
      ..updateProfile({'id': 7, 'name': 'Adib', 'photo': null});
    late String contentType;
    final api = AccountApi(
      session: session,
      baseUrl: base,
      client: MockClient((request) async {
        contentType = request.headers['content-type']!;
        expect(request.url.path, '/account/api/mobile/profile/photo/');
        expect(request.headers['Authorization'], 'Token abc123');
        return json({'id': 99, 'photo': '$base/media/p.jpg'});
      }),
    );

    final profile = await api.uploadProfilePhoto(
      bytes: [1, 2, 3],
      filename: 'p.jpg',
    );

    expect(contentType, startsWith('multipart/form-data'));
    expect(profile, {'id': 7, 'name': 'Adib', 'photo': '$base/media/p.jpg'});
  });

  test('profile tabs load posted items, favorites and reviews', () async {
    final api = apiFor(signedIn(), (request) {
      expect(request.headers['Authorization'], 'Token abc123');
      final item = {
        'id': 7,
        'title': 'Lamp',
        'price_display': 'Rp50.000',
        'location': 'Depok',
        'image_url': '/media/items/lamp.jpg',
      };
      return switch (request.url.path) {
        AccountApi.postedItemsPath => json([item]),
        AccountApi.favoriteItemsPath => json(<Object>[]),
        AccountApi.reviewsPath => json({
          'review_score': 4.5,
          'review_count': 2,
          'reviews': [
            {
              'reviewer': 'buyer',
              'rating': 4,
              'comment': 'Mantap',
              'created_at': '2026-12-01T10:00:00+07:00',
            },
          ],
        }),
        _ => throw StateError('Unexpected ${request.url}'),
      };
    });

    final posted = await api.listPostedItems();
    expect(posted.single.id, 7);
    expect(posted.single.photoUrl.toString(), '$base/media/items/lamp.jpg');
    expect(await api.listFavoriteItems(), isEmpty);

    final reviews = await api.getReviews();
    expect(reviews.label, '4.5 ★ (2 reviews)');
    expect(reviews.reviews.single.stars, '★★★★☆');
    expect(
      const ReviewSummary(score: null, count: 0, reviews: []).label,
      'No reviews yet',
    );
  });
}
