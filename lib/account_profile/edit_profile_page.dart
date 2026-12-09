import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:yelloved_mobile/account_profile/account_api.dart';
import 'package:yelloved_mobile/account_profile/account_ui.dart';
import 'package:yelloved_mobile/theme/app_assets.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key, required this.api, this.embedded = false});

  final AccountApi api;

  /// Shown as a tab inside AccountSettingsPage: no app bar of its own.
  final bool embedded;

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  static const _genders = {
    '': 'Not specified',
    'female': 'Female',
    'male': 'Male',
    'other': 'Other',
  };

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  DateTime? _dateOfBirth;
  String _gender = '';
  String? _photoUrl;
  bool _saving = false;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    final profile = widget.api.session.profile ?? const {};
    _name = TextEditingController(text: profile['first_name']?.toString());
    _email = TextEditingController(text: profile['email']?.toString());
    _phone = TextEditingController(text: profile['phone_number']?.toString());
    _dateOfBirth = DateTime.tryParse(
      profile['date_of_birth']?.toString() ?? '',
    );
    final gender = profile['gender']?.toString() ?? '';
    _gender = _genders.containsKey(gender) ? gender : '';
    _photoUrl = profile['photo']?.toString();
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 85,
      );
    } catch (error) {
      if (mounted) {
        showAccountSnack(context, 'Could not open the gallery: $error');
      }
      return;
    }
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final bytes = await file.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        throw const AccountApiException('Photos must be no larger than 5 MB.');
      }
      final profile = await widget.api.uploadProfilePhoto(
        bytes: bytes,
        filename: file.name,
      );
      if (!mounted) return;
      setState(() => _photoUrl = profile['photo']?.toString());
      showAccountSnack(context, 'Profile photo updated.');
    } catch (error) {
      if (mounted) showAccountSnack(context, accountErrorMessage(error));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(now.year - 20),
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (picked != null) setState(() => _dateOfBirth = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.api.updateProfile(
        name: _name.text,
        email: _email.text,
        phoneNumber: _phone.text,
        gender: _gender,
        dateOfBirth: _dateOfBirth,
        clearDateOfBirth: _dateOfBirth == null,
      );
      if (!mounted) return;
      showAccountSnack(context, 'Profile saved.');
      if (!widget.embedded) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showAccountSnack(context, accountErrorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photoUrl;
    final hasPhoto = photo != null && photo.isNotEmpty;
    final theme = Theme.of(context);
    final sectionStyle = theme.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
    );
    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(title: const Text('Edit profile')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppSizes.radius),
                child: Container(
                  width: 160,
                  height: 160,
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(AppSizes.radius),
                  ),
                  child: hasPhoto
                      ? Image.network(
                          photo,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Image.asset(
                            AppAssets.defaultProfile,
                            fit: BoxFit.cover,
                          ),
                        )
                      : Image.asset(
                          AppAssets.defaultProfile,
                          fit: BoxFit.cover,
                        ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: FilledButton(
                onPressed: _uploading ? null : _pickPhoto,
                child: _uploading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Choose photo'),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'JPG, PNG, GIF, or WEBP. Max 5 MB.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.gray),
            ),
            const SizedBox(height: 28),
            Text('Personal information', style: sectionStyle),
            const SizedBox(height: 16),
            AccountTextField(
              controller: _name,
              label: 'Name',
              hintText: 'Your name',
              textCapitalization: TextCapitalization.words,
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AccountFieldLabel('Date of birth'),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _pickDate,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 56),
                      alignment: Alignment.centerLeft,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _dateOfBirth == null
                                ? 'dd/mm/yyyy'
                                : '${_dateOfBirth!.day.toString().padLeft(2, '0')}/${_dateOfBirth!.month.toString().padLeft(2, '0')}/${_dateOfBirth!.year}',
                          ),
                        ),
                        if (_dateOfBirth != null)
                          IconButton(
                            tooltip: 'Clear date',
                            onPressed: () =>
                                setState(() => _dateOfBirth = null),
                            icon: const Icon(Icons.clear),
                          )
                        else
                          const Icon(Icons.calendar_today_outlined, size: 18),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const AccountFieldLabel('Gender'),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey(_gender),
              initialValue: _gender,
              decoration: const InputDecoration(border: OutlineInputBorder()),
              items: [
                for (final entry in _genders.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) => setState(() => _gender = value ?? ''),
            ),
            const SizedBox(height: 16),
            const Divider(color: AppColors.border),
            const SizedBox(height: 16),
            Text('Contact details', style: sectionStyle),
            const SizedBox(height: 16),
            AccountTextField(
              controller: _email,
              label: 'Email',
              hintText: 'you@example.com',
              keyboardType: TextInputType.emailAddress,
              validator: (value) {
                final email = value?.trim() ?? '';
                if (email.isEmpty) return null;
                return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)
                    ? null
                    : 'Enter a valid email address';
              },
            ),
            AccountTextField(
              controller: _phone,
              label: 'Phone number',
              hintText: 'e.g. +62 812 3456 7890',
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 8),
            AccountSubmitButton(label: 'Save', busy: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
