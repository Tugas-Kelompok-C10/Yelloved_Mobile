import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'direct_checkout_api.dart';

class OrderSuccessPage extends StatelessWidget {
  const OrderSuccessPage({
    super.key,
    required this.result,
    required this.itemName,
    required this.totalAmount,
  });

  final DirectCheckoutResult result;
  final String itemName;
  final String totalAmount;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(title: const Text('Order confirmation')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(24),
            shrinkWrap: true,
            children: [
              const SizedBox(height: 20),
              const CircleAvatar(
                radius: 34,
                backgroundColor: AppColors.lightYellow,
                child: Icon(
                  Icons.check_rounded,
                  color: AppColors.violet,
                  size: 42,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Order Successfully Placed!',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: AppColors.violet,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Terima kasih sudah berbelanja di Yelloved.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _OrderRow(label: 'Order ID', value: result.orderId),
                      const Divider(height: 24),
                      _OrderRow(
                        label: 'Product',
                        value: result.itemName.isEmpty ? itemName : result.itemName,
                      ),
                      const Divider(height: 24),
                      const _OrderRow(
                        label: 'Payment Method',
                        value: 'Cash on Delivery (COD)',
                      ),
                      const Divider(height: 24),
                      const _OrderRow(
                        label: 'Order Status',
                        value: 'Awaiting Payment',
                      ),
                      const Divider(height: 24),
                      _OrderRow(
                        label: 'Total Payment',
                        value: result.totalAmount == '0'
                            ? totalAmount
                            : result.totalAmount,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.of(context).popUntil(
                  (route) => route.isFirst,
                ),
                child: const Text('Kembali ke beranda'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 16),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
