
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'direct_checkout_api.dart';

class PaymentInstructionsPage extends StatelessWidget {
  const PaymentInstructionsPage({
    super.key,
    required this.result,
    required this.authorization,
    required this.baseUrl,
  });

  final DirectCheckoutResult result;
  final String authorization;
  final String baseUrl;

  @override
  Widget build(BuildContext context) {
    final isQris = result.paymentMethod == 'qris';
    final bank =
        (result.virtualAccountBank ?? '').toUpperCase();

    final expiry = result.expiryTime?.toLocal();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Payment instructions'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      isQris
                          ? 'Pay with QRIS'
                          : '$bank Virtual Account',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),

                    const SizedBox(height: 8),

                    Text(result.itemName),

                    const SizedBox(height: 4),

                    Text(
                      'Total Rp ${_formatAmount(result.totalAmount)}',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge,
                    ),

                    const SizedBox(height: 16),

                    _copyRow(
                      context,
                      'Order ID',
                      result.orderId,
                    ),

                    if (expiry != null)
                      Padding(
                        padding:
                            const EdgeInsets.only(top: 10),
                        child: Text(
                          'Payment expires: ${_formatDate(expiry)}',
                        ),
                      ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            if (isQris) ...[
              const Text(
                'Scan this QR code using a supported banking '
                'or e-wallet app.',
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 16),

              if (result.qrCodeUrl != null &&
                  result.qrCodeUrl!.isNotEmpty)
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(
                        color: Colors.black12,
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Image.network(
                      Uri.parse(baseUrl)
                          .resolve(
                            '/transactions/api/buy/'
                            '${result.orderId}/qris-image/',
                          )
                          .toString(),
                      headers: {
                        'Accept': 'image/*',
                        'Authorization': authorization,
                      },
                      width: 240,
                      height: 240,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) {
                        return const SizedBox(
                          width: 240,
                          height: 180,
                          child: Center(
                            child: Text(
                              'QR image could not be displayed. '
                              'Open the QR link below.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                )
              else
                const Text(
                  'QR code has not been returned by Midtrans.',
                ),

              if (result.qrCodeUrl != null &&
                  result.qrCodeUrl!.isNotEmpty) ...[
                const SizedBox(height: 12),
                SelectableText(result.qrCodeUrl!),
              ],
            ] else ...[
              const Text(
                'Use the following Virtual Account details to pay.',
              ),

              const SizedBox(height: 16),

              if (result.virtualAccountNumber != null &&
                  result.virtualAccountNumber!.isNotEmpty)
                _copyRow(
                  context,
                  'Virtual Account number',
                  result.virtualAccountNumber!,
                ),

              if (result.virtualAccountBillerCode != null &&
                  result.virtualAccountBillerCode!.isNotEmpty)
                _copyRow(
                  context,
                  'Biller code',
                  result.virtualAccountBillerCode!,
                ),

              if (result.virtualAccountBillKey != null &&
                  result.virtualAccountBillKey!.isNotEmpty)
                _copyRow(
                  context,
                  'Bill key',
                  result.virtualAccountBillKey!,
                ),

              if ((result.virtualAccountNumber ?? '').isEmpty &&
                  (result.virtualAccountBillKey ?? '').isEmpty)
                const Text(
                  'Virtual Account details have not been returned.',
                ),
            ],

            const SizedBox(height: 24),

            const Text(
              'This payment is processed in Midtrans Sandbox '
              'during development. Do not use a real payment '
              'for testing.',
              style: TextStyle(color: Colors.black54),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _copyRow(
    BuildContext context,
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium,
          ),

          const SizedBox(height: 4),

          Row(
            children: [
              Expanded(
                child: SelectableText(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

              IconButton(
                tooltip: 'Copy',
                onPressed: () {
                  Clipboard.setData(
                    ClipboardData(text: value),
                  );

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('$label copied.'),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatAmount(String raw) {
    final value = num.tryParse(raw);

    if (value == null) return raw;

    final rounded = value.round().toString();

    return rounded.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
  }

  String _formatDate(DateTime value) {
    String two(int number) =>
        number.toString().padLeft(2, '0');

    return '${two(value.day)}/${two(value.month)}/${value.year} '
        '${two(value.hour)}:${two(value.minute)}';
  }
}
