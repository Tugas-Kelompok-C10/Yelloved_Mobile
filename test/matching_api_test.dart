import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/item_matching/matching_api.dart';
import 'package:yelloved_mobile/item_matching/matching_models.dart';

const wantedId = '10761a89-7d9e-4e49-8506-c1e741add417';

Map<String, dynamic> requestJson({
  String status = 'pending',
  Object? contact,
}) => {
  'id': 7,
  'item': 3,
  'item_title': 'Kalkulator — Casio',
  'owner_username': 'adyra',
  'requester': 2,
  'requester_username': 'farhan',
  'offered_item': null,
  'offer_price': '45000.00',
  'message': 'COD di Balairung?',
  'status': status,
  'contact': contact,
  'created_at': '2026-12-01T10:00:00+07:00',
  'updated_at': '2026-12-01T11:00:00+07:00',
};

Map<String, dynamic> offerJson({String status = 'pending'}) => {
  'id': 9,
  'wanted_post': wantedId,
  'wanted_title': 'Buku Kalkulus',
  'item': null,
  'title': 'Photo offer',
  'image_url': '/media/item_offers/a.jpg',
  'offered_price': '50000.00',
  'price_display': 'Rp50.000',
  'offerer': 4,
  'offerer_username': 'cindy',
  'message': '',
  'status': status,
  'contact': null,
  'created_at': '2026-12-02T10:00:00+07:00',
  'updated_at': '2026-12-02T10:00:00+07:00',
};

http.Response jsonResponse(Object data, [int code = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(data)),
    code,
    headers: {'content-type': 'application/json'},
  );
}

AppSession signedIn() =>
    AppSession()..signIn(token: 'abc', usesTokenAuth: true);

MatchingApi apiWith(
  Future<http.Response> Function(http.Request) handler, {
  AppSession? session,
}) {
  return MatchingApi(
    session: session ?? signedIn(),
    client: MockClient(handler),
    baseUrl: 'https://example.com',
  );
}

void main() {
  test('Home matches use the session token and preserve direction', () async {
    final api = apiWith((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/item-matching/api/home-suggestions/');
      expect(request.headers['authorization'], 'Token abc');
      return jsonResponse([
        {
          'item_id': 3,
          'wanted_id': wantedId,
          'kind': 'wanted',
          'item_title': 'Desk lamp',
        },
      ]);
    });
    final result = (await api.fetchHomeSuggestions()).single;
    expect(result.wanted, isTrue);
    expect(result.match.itemId, 3);
  });

  test('Without login no request is sent', () async {
    var calls = 0;
    final api = apiWith((_) async {
      calls++;
      return jsonResponse({});
    }, session: AppSession());

    await expectLater(
      api.fetchDashboard(MatchingTab.incoming),
      throwsA(
        isA<MatchingApiException>().having(
          (e) => e.isUnauthorized,
          'isUnauthorized',
          true,
        ),
      ),
    );
    expect(calls, 0);
  });

  test('Request tab parses requests with UTF-8 and token header', () async {
    final api = apiWith((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/item-matching/api/');
      expect(request.url.queryParameters['tab'], 'sent');
      expect(request.headers['Authorization'], 'Token abc');
      return jsonResponse({
        'tab': 'sent',
        'results': [
          requestJson(
            status: 'accepted',
            contact: {'phone': '0812', 'wa_url': 'https://wa.me/62812'},
          ),
        ],
      });
    });

    final dashboard = await api.fetchDashboard(MatchingTab.sent);
    expect(dashboard.tab, MatchingTab.sent);
    expect(dashboard.offers, isEmpty);
    final request = dashboard.requests.single;
    expect(request.itemTitle, 'Kalkulator — Casio');
    expect(request.offerPrice, '45000.00');
    expect(request.offeredItemId, isNull);
    expect(request.status, MatchingStatus.accepted);
    expect(request.contact?.phone, '0812');
  });

  test('Offer tab parses photo offers and resolves media URL', () async {
    final api = apiWith(
      (_) async => jsonResponse({
        'tab': 'offers_received',
        'results': [offerJson(status: 'withdrawn')],
      }),
    );

    final dashboard = await api.fetchDashboard(MatchingTab.offersReceived);
    final offer = dashboard.offers.single;
    expect(dashboard.requests, isEmpty);
    expect(offer.isPhotoOffer, isTrue);
    expect(offer.wantedPostId, wantedId);
    expect(offer.status, MatchingStatus.withdrawn);
    expect(offer.contact, isNull);
    expect(
      api.absoluteUrl(offer.imageUrl),
      'https://example.com/media/item_offers/a.jpg',
    );
  });

  test('Create request sends only the fields that are set', () async {
    final api = apiWith((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/item-matching/api/item/3/request/');
      expect(jsonDecode(request.body), {
        'message': 'Halo',
        'offer_price': '45000',
      });
      return jsonResponse(requestJson(), 201);
    });

    final created = await api.createRequest(
      itemId: 3,
      message: 'Halo',
      offerPrice: '45000',
    );
    expect(created.id, 7);
  });

  test('Create offer posts item id to the wanted post', () async {
    final api = apiWith((request) async {
      expect(
        request.url.path,
        '/item-matching/api/wanted/$wantedId/offer-item/',
      );
      expect(jsonDecode(request.body), {'item': 5, 'message': ''});
      return jsonResponse({...offerJson(), 'item': 5}, 201);
    });

    final offer = await api.createOffer(wantedId: wantedId, itemId: 5);
    expect(offer.isPhotoOffer, isFalse);
  });

  test('Status actions hit the matching endpoints', () async {
    final paths = <String>[];
    final api = apiWith((request) async {
      expect(request.method, 'POST');
      paths.add(request.url.path);
      return request.url.path.contains('/request/')
          ? jsonResponse(requestJson())
          : jsonResponse(offerJson());
    });

    await api.acceptRequest(7);
    await api.rejectRequest(7);
    await api.cancelRequest(7);
    await api.acceptOffer(9);
    await api.rejectOffer(9);
    await api.withdrawOffer(9);

    expect(paths, [
      '/item-matching/api/request/7/accept/',
      '/item-matching/api/request/7/reject/',
      '/item-matching/api/request/7/cancel/',
      '/item-matching/api/offer/9/accept/',
      '/item-matching/api/offer/9/reject/',
      '/item-matching/api/offer/9/withdraw/',
    ]);
  });

  test('Suggestions parse score, reasons and null budget', () async {
    final api = apiWith((request) async {
      expect(request.url.path, '/item-matching/api/wanted/$wantedId/matches/');
      return jsonResponse([
        {
          'score': 5,
          'reasons': ['Same category', 'Within budget'],
          'item_id': 3,
          'item_title': 'Kalkulator',
          'item_price_display': 'Rp45.000',
          'wanted_id': wantedId,
          'wanted_title': 'Butuh kalkulator',
          'wanted_budget': null,
        },
      ]);
    });

    final match = (await api.fetchWantedSuggestions(wantedId)).single;
    expect(match.score, 5);
    expect(match.reasons, hasLength(2));
    expect(match.wantedBudget, isNull);
  });

  test('409 and field errors become readable exceptions', () async {
    final api = apiWith((request) async {
      if (request.url.path.endsWith('/accept/')) {
        return jsonResponse({
          'detail': 'This item is no longer available.',
        }, 409);
      }
      return jsonResponse({
        'offer_price': ['This field is required.'],
        'non_field_errors': ['You already have a pending request.'],
      }, 400);
    });

    await expectLater(
      api.acceptRequest(7),
      throwsA(
        isA<MatchingApiException>()
            .having((e) => e.isConflict, 'isConflict', true)
            .having((e) => e.message, 'message', contains('no longer')),
      ),
    );
    await expectLater(
      api.createRequest(itemId: 3),
      throwsA(
        isA<MatchingApiException>().having(
          (e) => e.message,
          'message',
          'offer_price: This field is required.\n'
              'You already have a pending request.',
        ),
      ),
    );
  });

  test('Contact without a phone number is treated as not set', () {
    expect(ItemRequest.fromJson(requestJson(contact: {'phone': ' '})).contact, isNull);
    expect(ItemRequest.fromJson(requestJson()).contact, isNull);
  });

  test('Buttons per tab follow the web dashboard', () {
    const pending = MatchingStatus.pending;
    expect(MatchingAction.forRow(MatchingTab.incoming, pending), [
      MatchingAction.accept,
      MatchingAction.reject,
    ]);
    expect(MatchingAction.forRow(MatchingTab.offersReceived, pending), [
      MatchingAction.accept,
      MatchingAction.reject,
    ]);
    expect(MatchingAction.forRow(MatchingTab.sent, pending), [
      MatchingAction.cancel,
    ]);
    expect(MatchingAction.forRow(MatchingTab.offersSent, pending), [
      MatchingAction.withdraw,
    ]);
    for (final tab in MatchingTab.values) {
      for (final status in MatchingStatus.values.where((s) => !s.isPending)) {
        expect(MatchingAction.forRow(tab, status), isEmpty);
      }
    }
    expect(
      matchingStatusMessage(MatchingTab.sent, MatchingStatus.pending),
      'Waiting for the item owner\u2019s decision.',
    );
    expect(
      matchingStatusMessage(MatchingTab.offersSent, MatchingStatus.rejected),
      'This offer was rejected.',
    );
    expect(
      matchingStatusMessage(MatchingTab.incoming, MatchingStatus.accepted),
      isNull,
    );
  });
}
