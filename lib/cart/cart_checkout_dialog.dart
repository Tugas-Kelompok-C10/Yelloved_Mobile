import 'package:flutter/material.dart';

class CartCheckoutDialog extends StatefulWidget {
  const CartCheckoutDialog({super.key, required this.total});

  final String total;

  @override
  State<CartCheckoutDialog> createState() => _CartCheckoutDialogState();
}

class _CartCheckoutDialogState extends State<CartCheckoutDialog> {
  final _form = GlobalKey<FormState>();
  final _location = TextEditingController();
  DateTime? _meeting;
  String? _timeError;

  @override
  void dispose() {
    _location.dispose();
    super.dispose();
  }

  Future<void> _selectMeeting() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      initialDate: _meeting ?? today,
      firstDate: today,
      lastDate: DateTime(today.year + 1, today.month, today.day),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: _meeting == null
          ? TimeOfDay.now()
          : TimeOfDay.fromDateTime(_meeting!),
    );
    if (time == null || !mounted) return;
    setState(() {
      _meeting = date.copyWith(hour: time.hour, minute: time.minute);
      _timeError = null;
    });
  }

  void _confirm() {
    final locationIsValid = _form.currentState!.validate();
    final meeting = _meeting;
    if (meeting == null || !meeting.isAfter(DateTime.now())) {
      setState(() => _timeError = 'Choose a future meeting date and time.');
      return;
    }
    if (!locationIsValid) return;
    Navigator.pop(context, (location: _location.text.trim(), time: meeting));
  }

  @override
  Widget build(BuildContext context) {
    final meeting = _meeting;
    final dateLabel = meeting == null
        ? 'Choose date and time'
        : '${MaterialLocalizations.of(context).formatShortDate(meeting)} · '
              '${TimeOfDay.fromDateTime(meeting).format(context)}';
    return AlertDialog(
      scrollable: true,
      title: const Text('Cash on delivery'),
      content: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Total ${widget.total}'),
            const SizedBox(height: 16),
            TextFormField(
              controller: _location,
              maxLength: 255,
              decoration: const InputDecoration(labelText: 'Meeting location'),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Enter a meeting location.'
                  : null,
            ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _selectMeeting, child: Text(dateLabel)),
            if (_timeError case final error?)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _confirm,
          child: const Text('Confirm checkout'),
        ),
      ],
    );
  }
}
