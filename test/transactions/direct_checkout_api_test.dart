import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/transactions/direct_checkout_api.dart';

void main() {
  test('COD checkout uses the available direct COD endpoint', () async {
    final api = DirectCheckoutApi(
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/transactions/api/checkout/cod/');
        expect(request.headers['authorization'], 'Token test');

        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['item_id'], 42);
        expect(body['cod_meeting_location'], 'Campus library');
        expect(
          DateTime.parse(body['cod_meeting_time'] as String).isUtc,
          isTrue,
        );
        expect(body.containsKey('payment_method'), isFalse);

        return http.Response('{"order_id":"COD-123"}', 201);
      }),
    );
    addTearDown(api.close);

    final result = await api.checkoutItem(
      itemId: 42,
      authorization: 'Token test',
      paymentMethod: 'cod',
      meetingLocation: 'Campus library',
      meetingTime: DateTime.utc(2027, 1, 1, 12),
    );

    expect(result.orderId, 'COD-123');
    expect(result.paymentMethod, 'cod');
  });

  test('QRIS checkout accepts a 200 response', () async {
    final api = DirectCheckoutApi(
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        expect(request.url.path, '/transactions/api/buy/42/');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body, {'address_id': 7, 'payment_method': 'qris'});

        return http.Response(
          jsonEncode({
            'order_id': 'QR-123',
            'item_name': 'Jaket',
            'total_amount': '150000.00',
            'payment_method': 'qris',
            'qr_code_url': 'https://example.test/qr',
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);

    final result = await api.checkoutItem(
      itemId: 42,
      authorization: 'Token test',
      paymentMethod: 'qris',
      addressId: 7,
    );

    expect(result.orderId, 'QR-123');
    expect(result.qrCodeUrl, 'https://example.test/qr');
  });

  test('checkout validation errors include field names', () async {
    final api = DirectCheckoutApi(
      baseUrl: 'https://example.test',
      client: MockClient(
        (_) async =>
            http.Response('{"address_id":["Alamat tidak valid."]}', 400),
      ),
    );
    addTearDown(api.close);

    expect(
      () => api.checkoutItem(
        itemId: 42,
        authorization: 'Token test',
        paymentMethod: 'qris',
        addressId: 7,
      ),
      throwsA(
        isA<DirectCheckoutException>().having(
          (error) => error.message,
          'message',
          contains('Address id: Alamat tidak valid.'),
        ),
      ),
    );
  });

  test('404 response explains missing checkout endpoint', () async {
    final api = DirectCheckoutApi(
      baseUrl: 'https://example.test',
      client: MockClient(
        (_) async => http.Response('{"detail":"Not found"}', 404),
      ),
    );
    addTearDown(api.close);

    expect(
      () => api.checkoutItem(
        itemId: 42,
        authorization: 'Token test',
        paymentMethod: 'qris',
        addressId: 7,
      ),
      throwsA(
        isA<DirectCheckoutException>()
            .having((error) => error.statusCode, 'statusCode', 404)
            .having((error) => error.message, 'message', 'Not found'),
      ),
    );
  });
}
