
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../theme/app_colors.dart';
import '../widgets/top_nav.dart';

import 'direct_checkout_api.dart';

class PaymentInstructionsPage extends StatefulWidget {
  const PaymentInstructionsPage({
    super.key,
    required this.result,
    required this.authorization,
    required this.baseUrl,
    this.itemImageUrl,
    this.onPaymentCompleted,
  });

  final DirectCheckoutResult result;
  final String authorization;
  final String baseUrl;
  final String? itemImageUrl;
  final VoidCallback? onPaymentCompleted;

  @override
  State<PaymentInstructionsPage> createState() =>
      _PaymentInstructionsPageState();
}

class _PaymentInstructionsPageState extends State<PaymentInstructionsPage> {
  Timer? _statusTimer;
  String _paymentStatus = 'pending';
  bool _checkingStatus = false;
  bool _navigatingToTransactions = false;

  String get _method => widget.result.paymentMethod.toLowerCase();
  bool get _isQris => _method == 'qris';
  bool get _isVa =>
      _method == 'va' ||
      _method.contains('virtual') ||
      _method == 'bank_transfer';
  bool get _needsPaymentPolling => _isQris || _isVa;
  bool get _isPaid => const {
    'paid',
    'settlement',
    'capture',
    'success',
    'completed',
  }
      .contains(_paymentStatus.toLowerCase());

  @override
  void initState() {
    super.initState();
    if (_needsPaymentPolling) {
      _refreshPaymentStatus();
      _statusTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _refreshPaymentStatus(),
      );
    }
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshPaymentStatus() async {
    if (_checkingStatus || _isPaid) return;
    _checkingStatus = true;
    try {
      final orderId = Uri.encodeComponent(widget.result.orderId);
      final response = await http.get(
        Uri.parse(
          '${widget.baseUrl}/transactions/api/$orderId/',
        ),
        headers: {
          'Accept': 'application/json',
          'Authorization': widget.authorization,
        },
      );
      if (response.statusCode != 200) return;
      final data = jsonDecode(response.body);
      if (data is! Map) return;
      final status = data['payment_status']?.toString();
      if (status == null || status.isEmpty || !mounted) return;
      setState(() => _paymentStatus = status);
      if (_isPaid) {
        _statusTimer?.cancel();
        widget.onPaymentCompleted?.call();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openTransactions();
        });
      }
    } catch (_) {
      // Keep the payment instructions visible when status polling fails.
    } finally {
      _checkingStatus = false;
    }
  }

  void _openTransactions() {
    if (_navigatingToTransactions) return;
    _navigatingToTransactions = true;
    _statusTimer?.cancel();
    final selectTransactions =
        HomeTabScope.maybeOf(context)?.selectTransactions;
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    selectTransactions?.call();
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final isQris = _isQris;
    final bank =
        (result.virtualAccountBank ?? '').toUpperCase();

    final expiry = result.expiryTime?.toLocal();

    if (_needsPaymentPolling) {
      return Scaffold(
        appBar: AppBar(title: const Text('Payment instructions')),
        body: SafeArea(
          child: _paymentCheckoutLayout(context, result, expiry),
        ),
      );
    }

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
                if (_isPaid)
                  Card(
                    color: AppColors.lightYellow,
                    child: const Padding(
                      padding: EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_outline, color: AppColors.violet),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Payment received. QRIS payment is complete.',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Waiting for payment. Status is checked automatically.',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Refresh payment status',
                            onPressed: _refreshPaymentStatus,
                            icon: const Icon(Icons.refresh),
                          ),
                        ],
                      ),
                    ),
                  ),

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
                    child: _qrisImage(result.qrCodeUrl!),
                  ),
                )
              else
                const Text(
                  'QR code has not been returned by Midtrans.',
                ),

              if (result.qrCodeUrl != null &&
                  result.qrCodeUrl!.isNotEmpty) ...[
                const SizedBox(height: 12),
                _copyRow(context, 'QR code image URL', result.qrCodeUrl!),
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

  Widget _paymentCheckoutLayout(
    BuildContext context,
    DirectCheckoutResult result,
    DateTime? expiry,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 820;
        final paymentCard = _paymentMethodCard(context, result, expiry);
        final orderCard = _orderSummary(context, result, expiry);

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              children: [
                Text(
                  'PAYMENT INSTRUCTIONS',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.textHover,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Complete Your Payment',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: AppColors.violet,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _isQris
                      ? 'Complete your order payment using QRIS.'
                      : 'Complete your order payment using Virtual Account.',
                ),
                const SizedBox(height: 24),
                if (isWide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 7, child: paymentCard),
                      const SizedBox(width: 20),
                      Expanded(flex: 4, child: orderCard),
                    ],
                  )
                else ...[
                  paymentCard,
                  const SizedBox(height: 16),
                  orderCard,
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _paymentMethodCard(
    BuildContext context,
    DirectCheckoutResult result,
    DateTime? expiry,
  ) {
    if (_isVa) return _virtualAccountPaymentCard(context, result, expiry);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: AppColors.violetLightHover,
                  foregroundColor: AppColors.violet,
                  child: Text('QR', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'QRIS Payment',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Text('Pay using an app that supports QRIS.'),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 28),
            if (result.qrCodeUrl != null && result.qrCodeUrl!.isNotEmpty)
              Center(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.lightPaper,
                    border: Border.all(color: AppColors.violetLightHover),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _qrisImage(result.qrCodeUrl!),
                      const SizedBox(height: 10),
                      const Text(
                        'Scan this QR code using a payment app that supports QRIS.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'QR code has not been returned by Midtrans.',
                  textAlign: TextAlign.center,
                ),
              ),
            if (result.qrCodeUrl != null && result.qrCodeUrl!.isNotEmpty) ...[
              const SizedBox(height: 16),
              _copyRow(context, 'QR code image URL', result.qrCodeUrl!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _orderSummary(
    BuildContext context,
    DirectCheckoutResult result,
    DateTime? expiry,
  ) {
    final status = _isPaid ? 'Paid' : 'Awaiting Payment';
    final bank = (result.virtualAccountBank ?? '').toUpperCase();
    final paymentMethod = _isVa
        ? 'Virtual Account${bank.isEmpty ? '' : ' ($bank)'}'
        : 'QRIS';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'YELLOVED MARKETPLACE',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.textHover,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Order Summary',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.lightPaper,
                border: Border.all(color: AppColors.violetLightHover),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: _summaryRow('Order ID', result.orderId),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (widget.itemImageUrl != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      widget.itemImageUrl!,
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.square(
                        dimension: 56,
                        child: Icon(Icons.image_outlined),
                      ),
                    ),
                  )
                else
                  const SizedBox.square(
                    dimension: 56,
                    child: Icon(Icons.image_outlined),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        result.itemName.isEmpty ? 'Product' : result.itemName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      const Text('1 item'),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 28),
            _summaryRow('Payment Method', paymentMethod),
            const SizedBox(height: 14),
            _summaryRow('Status', status),
            if (expiry != null) ...[
              const SizedBox(height: 14),
              _summaryRow('Expires', _formatDate(expiry)),
            ],
            const Divider(height: 28),
            const Text('Total Payment'),
            const SizedBox(height: 4),
            Text(
              'Rp${_formatAmount(result.totalAmount)}',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: AppColors.violet,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Order details are retrieved from your saved transaction. '
              'Payment status is checked automatically.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.gray,
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _openTransactions,
                child: const Text('Back to My Orders'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String value) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: Text(label)),
      const SizedBox(width: 12),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    ],
  );

  Widget _virtualAccountPaymentCard(
    BuildContext context,
    DirectCheckoutResult result,
    DateTime? expiry,
  ) {
    final bank = (result.virtualAccountBank ?? '').toUpperCase();
    final accountNumber = result.virtualAccountNumber ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: AppColors.violetLightHover,
                  foregroundColor: AppColors.violet,
                  child: Text('VA', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Virtual Account',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Text('Transfer using your preferred bank.'),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 28),
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.lightPaper,
                border: Border.all(color: AppColors.violetLightHover),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Virtual Account Number'),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            accountNumber.isEmpty
                                ? 'Virtual Account number is not available yet.'
                                : accountNumber,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  color: AppColors.violet,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                        if (accountNumber.isNotEmpty)
                          IconButton(
                            tooltip: 'Copy Virtual Account number',
                            onPressed: () => _copyValue(
                              context,
                              'Virtual Account number',
                              accountNumber,
                            ),
                            icon: const Icon(Icons.copy_rounded),
                          ),
                      ],
                    ),
                    Text(
                      bank.isEmpty
                          ? 'Make a transfer using the selected bank.'
                          : 'Make a transfer through $bank Bank.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (expiry != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Payment deadline: ${_formatDate(expiry)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'How to Pay',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            _instructionStep(
              '1',
              'Open your banking app or banking service for the selected bank.',
            ),
            _instructionStep(
              '2',
              'Select the Virtual Account menu and enter the VA number above.',
            ),
            _instructionStep(
              '3',
              'Check the payment amount and order details before confirming the transfer.',
            ),
            const Divider(height: 28),
            Row(
              children: [
                const Icon(Icons.circle, size: 9, color: AppColors.boardWood),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Your payment status will update after confirmation from Midtrans.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh payment status',
                  onPressed: _refreshPaymentStatus,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _instructionStep(String number, String instruction) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 13,
          backgroundColor: AppColors.violetLightHover,
          foregroundColor: AppColors.violet,
          child: Text(
            number,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(instruction),
        )),
      ],
    ),
  );

  Widget _qrisImage(String qrCodeUrl) {
    final proxyUrl = Uri.parse(widget.baseUrl)
        .resolve(
          '/transactions/api/'
          '${Uri.encodeComponent(widget.result.orderId)}/qris-image/',
        )
        .toString();

    return Image.network(
      qrCodeUrl,
      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      width: 240,
      height: 240,
      fit: BoxFit.contain,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : const SizedBox.square(
              dimension: 240,
              child: Center(child: CircularProgressIndicator()),
            ),
      errorBuilder: (context, error, stackTrace) => Image.network(
        proxyUrl,
        headers: {
          'Accept': 'image/*',
          'Authorization': widget.authorization,
        },
        width: 240,
        height: 240,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const SizedBox(
          width: 240,
          height: 180,
          child: Center(
            child: Text(
              'QR image could not be displayed. Copy the QR image URL below.',
              textAlign: TextAlign.center,
            ),
          ),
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
                onPressed: () => _copyValue(context, label, value),
                icon: const Icon(Icons.copy_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _copyValue(
    BuildContext context,
    String label,
    String value,
  ) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label copied.')),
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
