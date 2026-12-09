
import 'package:flutter/material.dart';

import 'direct_checkout_api.dart';

class BuyPaymentSelection {
  const BuyPaymentSelection({
    required this.paymentMethod,
    this.addressId,
    this.bankCode,
  });

  final String paymentMethod;
  final int? addressId;
  final String? bankCode;
}

class BuyPaymentDialog extends StatefulWidget {
  const BuyPaymentDialog({
    super.key,
    required this.total,
    required this.addresses,
  });

  final String total;
  final List<CheckoutAddressOption> addresses;

  @override
  State<BuyPaymentDialog> createState() =>
      _BuyPaymentDialogState();
}

class _BuyPaymentDialogState extends State<BuyPaymentDialog> {
  // Yelloved colors
  static const Color primaryPurple = Color(0xFF48134D);
  static const Color selectedPurple = Color(0xFFF5EFF7);
  static const Color selectedBorder = Color(0xFFB18AC0);
  static const Color creamBorder = Color(0xFFECE1BD);
  static const Color creamBackground = Color(0xFFFFFCF5);
  static const Color secondaryText = Color(0xFF858092);

  String _method = 'cod';
  String _bankCode = 'bca';
  int? _addressId;

  @override
  void initState() {
    super.initState();

    final defaultAddress =
        widget.addresses.where((a) => a.isDefault);

    if (defaultAddress.isNotEmpty) {
      _addressId = defaultAddress.first.id;
    } else if (widget.addresses.isNotEmpty) {
      _addressId = widget.addresses.first.id;
    }
  }

  bool get _needsAddress =>
      _method == 'qris' || _method == 'va';

  bool get _canContinue =>
      !_needsAddress || _addressId != null;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: creamBackground,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(
          color: creamBorder,
          width: 1,
        ),
      ),

      titlePadding: const EdgeInsets.fromLTRB(
        24,
        24,
        24,
        8,
      ),

      contentPadding: const EdgeInsets.fromLTRB(
        24,
        8,
        24,
        12,
      ),

      actionsPadding: const EdgeInsets.fromLTRB(
        24,
        8,
        24,
        20,
      ),

      title: const Text(
        'Choose payment method',
        style: TextStyle(
          color: primaryPurple,
          fontSize: 22,
          fontWeight: FontWeight.w800,
        ),
      ),

      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Total amount
              Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Text(
                  'Total ${widget.total}',
                  style: const TextStyle(
                    color: primaryPurple,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),

              // Payment methods
              _methodTile(
                value: 'cod',
                code: 'COD',
                title: 'Cash on delivery (COD)',
                subtitle: 'Pay the seller when you meet.',
                icon: Icons.handshake_outlined,
              ),

              _methodTile(
                value: 'qris',
                code: 'QR',
                title: 'QRIS',
                subtitle: 'Scan the QR code to pay.',
                icon: Icons.qr_code_2_rounded,
              ),

              _methodTile(
                value: 'va',
                code: 'VA',
                title: 'Virtual Account',
                subtitle: 'Pay by bank transfer.',
                icon: Icons.account_balance_outlined,
              ),

              // Shipping address section
              if (_needsAddress) ...[
                const SizedBox(height: 22),

                _sectionTitle('Shipping address'),

                const SizedBox(height: 10),

                if (widget.addresses.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: selectedPurple,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selectedBorder,
                      ),
                    ),
                    child: const Text(
                      'No saved address yet. Add a shipping '
                      'address from your account before using '
                      'QRIS or Virtual Account.',
                      style: TextStyle(
                        color: secondaryText,
                        fontSize: 13,
                      ),
                    ),
                  )
                else
                  DropdownButtonFormField<int>(
                    value: _addressId,
                    isExpanded: true,
                    decoration: _dropdownDecoration(),
                    items: [
                      for (final address in widget.addresses)
                        DropdownMenuItem<int>(
                          value: address.id,
                          child: Text(
                            address.displayText,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _addressId = value;
                      });
                    },
                  ),
              ],

              // Bank selection section
              if (_method == 'va' &&
                  widget.addresses.isNotEmpty) ...[
                const SizedBox(height: 18),

                _sectionTitle('Select bank'),

                const SizedBox(height: 10),

                DropdownButtonFormField<String>(
                  value: _bankCode,
                  isExpanded: true,
                  decoration: _dropdownDecoration(),
                  items: const [
                    DropdownMenuItem(
                      value: 'bca',
                      child: Text('BCA'),
                    ),
                    DropdownMenuItem(
                      value: 'bni',
                      child: Text('BNI'),
                    ),
                    DropdownMenuItem(
                      value: 'bri',
                      child: Text('BRI'),
                    ),
                    DropdownMenuItem(
                      value: 'mandiri',
                      child: Text('Mandiri'),
                    ),
                    DropdownMenuItem(
                      value: 'permata',
                      child: Text('Permata'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        _bankCode = value;
                      });
                    }
                  },
                ),
              ],
            ],
          ),
        ),
      ),

      // Dialog actions
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(
            foregroundColor: primaryPurple,
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
          ),
          child: const Text(
            'Cancel',
            style: TextStyle(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        FilledButton(
          onPressed: _canContinue
              ? () {
                  Navigator.pop(
                    context,
                    BuyPaymentSelection(
                      paymentMethod: _method,
                      addressId: _needsAddress
                          ? _addressId
                          : null,
                      bankCode:
                          _method == 'va' ? _bankCode : null,
                    ),
                  );
                }
              : null,
          style: FilledButton.styleFrom(
            backgroundColor: primaryPurple,
            disabledBackgroundColor: Colors.grey.shade300,
            foregroundColor: const Color(0xFFFFF4C8),
            disabledForegroundColor: Colors.grey.shade600,
            padding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 13,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
          ),
          child: const Text(
            'Continue',
            style: TextStyle(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  // Payment method card
  Widget _methodTile({
    required String value,
    required String code,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final bool isSelected = _method == value;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: () {
            setState(() {
              _method = value;
            });
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 12,
            ),
            decoration: BoxDecoration(
              color: isSelected
                  ? selectedPurple
                  : Colors.white,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: isSelected
                    ? selectedBorder
                    : creamBorder,
                width: isSelected ? 1.3 : 1,
              ),
            ),
            child: Row(
              children: [
                // Radio button
                Radio<String>(
                  value: value,
                  groupValue: _method,
                  activeColor: primaryPurple,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize:
                      MaterialTapTargetSize.shrinkWrap,
                  onChanged: (newValue) {
                    if (newValue != null) {
                      setState(() {
                        _method = newValue;
                      });
                    }
                  },
                ),

                const SizedBox(width: 5),

                // Payment icon container
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: primaryPurple,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: code == 'COD'
                        ? const Text(
                            'COD',
                            style: TextStyle(
                              color: Color(0xFFFFF4C8),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          )
                        : code == 'QR'
                            ? const Icon(
                                Icons.qr_code_2_rounded,
                                color: Color(0xFFFFF4C8),
                                size: 25,
                              )
                            : const Icon(
                                Icons.account_balance_rounded,
                                color: Color(0xFFFFF4C8),
                                size: 23,
                              ),
                  ),
                ),

                const SizedBox(width: 12),

                // Payment title and description
                Expanded(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: primaryPurple,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(height: 4),

                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: secondaryText,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 4),

                // Small payment icon
                Icon(
                  icon,
                  color: const Color(0xFF789198),
                  size: 21,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Section title
  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: primaryPurple,
        fontSize: 14,
        fontWeight: FontWeight.w800,
      ),
    );
  }

  // Dropdown decoration
  InputDecoration _dropdownDecoration() {
    return InputDecoration(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 14,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: creamBorder,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: creamBorder,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: primaryPurple,
          width: 1.5,
        ),
      ),
    );
  }
}
