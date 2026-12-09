import 'package:flutter/material.dart';
import 'package:yelloved_mobile/cart/cart_checkout_dialog.dart';
import 'package:yelloved_mobile/items/catalogue_api.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';

import 'direct_checkout_api.dart';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({
    super.key,
    required this.item,
    required this.authorization,
    required this.baseUrl,
  });

  final CatalogueItem item;
  final String authorization;
  final String baseUrl;

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  late final _api = DirectCheckoutApi(baseUrl: widget.baseUrl);
  List<CheckoutAddressOption> _addresses = [];
  int? _addressId;
  String? _addressError;
  String? _method;
  String _bankCode = 'bca';
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadAddresses();
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _loadAddresses() async {
    try {
      final addresses = await _api.fetchAddresses(
        authorization: widget.authorization,
      );
      if (!mounted) return;
      setState(() {
        _addresses = addresses;
        CheckoutAddressOption? defaultAddress;
        for (final address in addresses) {
          if (address.isDefault) {
            defaultAddress = address;
            break;
          }
        }
        _addressId = defaultAddress?.id ??
            (addresses.isEmpty ? null : addresses.first.id);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _addressError = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _pay() async {
    final method = _method;
    if (method == null || _submitting) return;
    if (method != 'cod' && _addressId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih alamat pengiriman terlebih dahulu.')),
      );
      return;
    }
    String? location;
    DateTime? time;
    if (method == 'cod') {
      final meetup = await showDialog<({String location, DateTime time})>(
        context: context,
        builder: (_) => CartCheckoutDialog(total: widget.item.price),
      );
      if (meetup == null || !mounted) return;
      location = meetup.location;
      time = meetup.time;
    }
    setState(() => _submitting = true);
    try {
      final result = await _api.checkoutItem(
        itemId: widget.item.id,
        authorization: widget.authorization,
        paymentMethod: method,
        addressId: method == 'cod' ? null : _addressId,
        bankCode: method == 'va' ? _bankCode : null,
        meetingLocation: location,
        meetingTime: time,
      );
      if (mounted) Navigator.pop(context, result);
    } on DirectCheckoutException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Checkout gagal diproses. Coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    CheckoutAddressOption? selectedAddress;
    for (final address in _addresses) {
      if (address.id == _addressId) {
        selectedAddress = address;
        break;
      }
    }
    return Scaffold(
      backgroundColor: AppColors.lightPaper,
      appBar: AppBar(title: const Text('Checkout')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth > 800;
                  final addressCard = _addressSection(selectedAddress);
                  final paymentCard = _paymentSection();
                  final summaryCard = _summarySection();
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1100),
                      child: ListView(
                        padding: const EdgeInsets.all(24),
                        children: [
                          const Text(
                            'Checkout',
                            style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          const Text('Pastikan alamat dan detail pesanan sudah benar.'),
                          const SizedBox(height: 24),
                          if (wide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 7,
                                  child: Column(children: [addressCard, const SizedBox(height: 24), paymentCard]),
                                ),
                                const SizedBox(width: 24),
                                Expanded(flex: 3, child: summaryCard),
                              ],
                            )
                          else ...[
                            addressCard,
                            const SizedBox(height: 20),
                            summaryCard,
                            const SizedBox(height: 20),
                            paymentCard,
                          ],
                          const SizedBox(height: 20),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FilledButton(
                              onPressed: _method == null || _submitting ? null : _pay,
                              child: _submitting
                                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Text('Pay Now'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget _section({required String number, required String title, required Widget child}) =>
      Card(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(radius: 17, backgroundColor: AppColors.violet, child: Text(number, style: const TextStyle(color: AppColors.text))),
              const SizedBox(width: 12),
              Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 18),
            child,
          ]),
        ),
      );

  Widget _addressSection(CheckoutAddressOption? address) => _section(
    number: '01',
    title: 'Shipping Address',
    child: _addresses.isEmpty
        ? Text(_addressError ?? 'Belum ada alamat tersimpan. Tambahkan alamat melalui halaman akun.')
        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButtonFormField<int>(
              value: _addressId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Pilih alamat pengiriman'),
              items: [for (final item in _addresses) DropdownMenuItem(value: item.id, child: Text('${item.label} — ${item.recipientName}', overflow: TextOverflow.ellipsis))],
              onChanged: (value) => setState(() => _addressId = value),
            ),
            if (address != null) ...[
              const SizedBox(height: 12),
              Text(address.displayText),
              Text('${address.phoneNumber}${address.isDefault ? ' · DEFAULT' : ''}'),
            ],
          ]),
  );

  Widget _summarySection() => _section(
    number: '∑',
    title: 'Order Summary',
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (widget.item.photoUrl != null)
          ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(widget.item.photoUrl.toString(), width: 72, height: 72, fit: BoxFit.cover))
        else
          const SizedBox(width: 72, height: 72, child: Icon(Icons.image_outlined)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(widget.item.title, style: const TextStyle(fontWeight: FontWeight.w700)), const SizedBox(height: 6), Text(widget.item.price, style: const TextStyle(color: AppColors.violet, fontWeight: FontWeight.w700)), const Text('Jumlah: 1')]))
      ]),
      const Divider(height: 28),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Total Amount'), Text(widget.item.price, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))]),
    ]),
  );

  Widget _paymentSection() => _section(
    number: '02',
    title: 'Payment Method',
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Pilih metode pembayaran yang paling sesuai.'),
      const SizedBox(height: 12),
      _methodTile('cod', 'COD', 'Bayar langsung ke penjual saat bertemu.'),
      _methodTile('qris', 'QRIS', 'Bayar menggunakan aplikasi yang mendukung QRIS.'),
      _methodTile('va', 'Virtual Account', 'Transfer melalui rekening bank.'),
      if (_method == 'va') Padding(
        padding: const EdgeInsets.only(left: 52, top: 4),
        child: DropdownButtonFormField<String>(
          value: _bankCode,
          decoration: const InputDecoration(labelText: 'Pilih bank'),
          items: const [DropdownMenuItem(value: 'bca', child: Text('BCA')), DropdownMenuItem(value: 'bni', child: Text('BNI')), DropdownMenuItem(value: 'bri', child: Text('BRI')), DropdownMenuItem(value: 'mandiri', child: Text('Mandiri')), DropdownMenuItem(value: 'permata', child: Text('Permata'))],
          onChanged: (value) { if (value != null) setState(() => _bankCode = value); },
        ),
      ),
    ]),
  );

  Widget _methodTile(String value, String title, String subtitle) {
    final selected = _method == value;
    return Card(
      color: selected ? const Color(0xFFF5EFF7) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: selected ? const Color(0xFFB18AC0) : AppColors.border)),
      child: RadioListTile<String>(
        value: value,
        groupValue: _method,
        onChanged: (choice) => setState(() => _method = choice),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        secondary: CircleAvatar(backgroundColor: AppColors.violet, child: Text(value == 'va' ? 'VA' : value.toUpperCase(), style: const TextStyle(color: AppColors.text, fontSize: 11, fontWeight: FontWeight.w800))),
      ),
    );
  }
}
