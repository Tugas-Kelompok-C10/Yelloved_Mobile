import 'dart:async' show unawaited;
import 'dart:math';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';
import 'package:yelloved_mobile/wanted_board/wanted_api.dart';
import 'package:yelloved_mobile/wanted_board/wanted_offer_draft_store.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post.dart';

class WantedOfferForm extends StatefulWidget {
  const WantedOfferForm({
    super.key,
    required this.post,
    required this.api,
    required this.draftOwnerId,
    required this.onLoginRequired,
  });

  final WantedPost post;
  final WantedApi api;
  final String draftOwnerId;
  final Future<void> Function() onLoginRequired;

  @override
  State<WantedOfferForm> createState() => _WantedOfferFormState();
}

class _WantedOfferFormState extends State<WantedOfferForm> {
  static const _maxPhotoBytes = 5 * 1024 * 1024;
  static const _allowedExtensions = {'jpg', 'jpeg', 'png', 'webp'};

  final _formKey = GlobalKey<FormState>();
  final _priceController = TextEditingController();
  final _messageController = TextEditingController();
  String? _photoName;
  Uint8List? _photoBytes;
  String? _photoError;
  bool _sending = false;
  bool _restoringDraft = true;
  bool _editedDuringRestore = false;
  bool _dirty = false;
  bool _allowPop = false;
  bool _exitPromptOpen = false;
  late final String _submissionId = _uuidV4();
  final _draftStore = const WantedOfferDraftStore();
  late final String _draftKey = _draftStore.key(
    ownerId: widget.draftOwnerId,
    wantedPostId: widget.post.id,
  );

  bool get _hasContent =>
      _priceController.text.trim().isNotEmpty ||
      _messageController.text.trim().isNotEmpty ||
      _photoBytes != null;

  @override
  void initState() {
    super.initState();
    _priceController.addListener(_markDirty);
    _messageController.addListener(_markDirty);
    unawaited(_restoreDraft());
  }

  @override
  void dispose() {
    _priceController.removeListener(_markDirty);
    _messageController.removeListener(_markDirty);
    _priceController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (_restoringDraft) {
      if (_hasContent) _editedDuringRestore = true;
      return;
    }
    if (_dirty || !_hasContent) return;
    setState(() => _dirty = true);
  }

  Future<void> _restoreDraft() async {
    try {
      final draft = await _draftStore.read(_draftKey);
      if (!mounted) return;
      if (draft != null && !_hasContent && !_editedDuringRestore) {
        _priceController.text = draft.price;
        _messageController.text = draft.message;
        if (draft.photoBytes != null && draft.photoName != null) {
          _photoBytes = draft.photoBytes;
          _photoName = draft.photoName;
        }
        _dirty = _hasContent;
        if (_dirty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _showInfo('Offer draft restored on this device.');
          });
        }
      }
    } catch (_) {
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showInfo(
              'Could not load the saved offer draft. You can continue.',
            );
          }
        });
      }
    } finally {
      _restoringDraft = false;
      if (_editedDuringRestore) _dirty = _hasContent;
      if (mounted) setState(() {});
    }
  }

  Future<void> _requestClose() async {
    if (_sending || _exitPromptOpen) return;
    if (!_dirty || !_hasContent) {
      Navigator.pop(context);
      return;
    }

    _exitPromptOpen = true;
    try {
      final choice = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: AppColors.lightYellow,
          title: const Text('Save your offer draft?'),
          content: const Text(
            'Keep your photo, price, and message on this device, or discard them.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'keep'),
              child: const Text('Keep editing'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(dialogContext, 'discard'),
              child: const Text('Discard'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, 'save'),
              child: const Text('Save draft'),
            ),
          ],
        ),
      );
      if (choice == null || choice == 'keep' || !mounted) return;

      String feedback;
      if (choice == 'save') {
        await _draftStore.write(
          _draftKey,
          WantedOfferDraft(
            price: _priceController.text,
            message: _messageController.text,
            photoName: _photoName,
            photoBytes: _photoBytes,
          ),
        );
        feedback = 'Offer draft saved on this device.';
      } else {
        await _draftStore.delete(_draftKey);
        feedback = 'Offer draft discarded.';
      }

      if (!mounted) return;
      setState(() => _allowPop = true);
      await Future<void>.delayed(Duration.zero);
      if (mounted) Navigator.pop(context, feedback);
    } catch (_) {
      if (mounted) {
        _showError('Could not save the draft. Your changes are still here.');
      }
    } finally {
      _exitPromptOpen = false;
    }
  }

  void _showInfo(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickPhoto() async {
    FocusScope.of(context).unfocus();
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.image,
        allowedExtensions: _allowedExtensions.toList(),
      );
      final file = files.isEmpty ? null : files.first;
      if (file == null || !mounted) return;

      final extension = file.extension?.toLowerCase();
      if (extension == null || !_allowedExtensions.contains(extension)) {
        setState(() => _photoError = 'Choose a JPG, JPEG, PNG, or WEBP image.');
        return;
      }
      final knownSize = file.lengthSync();
      if (knownSize != null && knownSize > _maxPhotoBytes) {
        setState(() => _photoError = 'The image must be 5 MB or smaller.');
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > _maxPhotoBytes) {
        setState(() => _photoError = 'The image must be 5 MB or smaller.');
        return;
      }
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final width = image.width;
      final height = image.height;
      image.dispose();
      codec.dispose();
      if (width > 4096 || height > 4096) {
        setState(
          () =>
              _photoError = 'The image must be 4096 × 4096 pixels or smaller.',
        );
        return;
      }
      setState(() {
        _photoName = file.name;
        _photoBytes = bytes;
        _photoError = null;
        _dirty = true;
      });
    } catch (error) {
      if (error is WantedApiException &&
          (error.statusCode == 401 || error.statusCode == 403)) {
        if (mounted) Navigator.pop(context);
        await widget.onLoginRequired();
      } else if (mounted) {
        _showError(error.toString());
      }
    }
  }

  Future<void> _submit() async {
    final isValid = _formKey.currentState?.validate() ?? false;
    if (_photoName == null || _photoBytes == null) {
      setState(() => _photoError = 'Please add a photo of your item.');
    }
    if (!isValid || _photoName == null || _photoBytes == null) return;

    FocusScope.of(context).unfocus();
    setState(() => _sending = true);
    try {
      final message = await widget.api.sendPhotoOffer(
        wantedId: widget.post.id,
        submissionId: _submissionId,
        imageName: _photoName!,
        imageBytes: _photoBytes!,
        price: _priceController.text.trim(),
        description: _messageController.text.trim(),
      );
      var feedback = message;
      try {
        await _draftStore.delete(_draftKey);
      } catch (_) {
        feedback =
            '$message Your saved draft could not be cleared from this device.';
      }
      if (!mounted) return;
      setState(() => _allowPop = true);
      await Future<void>.delayed(Duration.zero);
      if (mounted) Navigator.pop(context, feedback);
    } catch (error) {
      if (mounted) _showError(error.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final maxHeight = MediaQuery.sizeOf(context).height * .9;
    return PopScope<String>(
      canPop: _allowPop || !_dirty || !_hasContent,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestClose());
      },
      child: SafeArea(
        top: false,
        child: AnimatedPadding(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: EdgeInsets.only(bottom: viewInsets.bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: AppColors.border,
                          borderRadius: BorderRadius.circular(
                            AppSizes.radiusPill,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Got this item?',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Share what you have with @${widget.post.requesterUsername}.',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: _sending ? null : _requestClose,
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _fieldLabel(context, 'Item photo', isRequired: true),
                    const SizedBox(height: 8),
                    _photoPicker(context),
                    const SizedBox(height: 6),
                    Text(
                      'JPG, JPEG, PNG, or WEBP; maximum 5 MB and '
                      '4096 × 4096 pixels.',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: AppColors.gray),
                    ),
                    if (_photoError != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _photoError!,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: AppColors.error),
                      ),
                    ],
                    const SizedBox(height: 18),
                    _fieldLabel(context, 'Your price', isRequired: true),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _priceController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: false,
                      ),
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        prefix: Text(
                          'Rp',
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(color: AppColors.gray),
                        ),
                        hintText: '150000',
                      ),
                      validator: (value) {
                        final raw = value?.trim() ?? '';
                        if (raw.isEmpty) return 'Enter your price.';
                        if (!RegExp(r'^\d+$').hasMatch(raw)) {
                          return 'Use numbers only.';
                        }
                        if (raw.length > 12) return 'Maximum is 12 digits.';
                        final price = int.tryParse(raw);
                        if (price == null || price <= 0) {
                          return 'Enter a price greater than zero.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 18),
                    _fieldLabel(context, 'Message', isRequired: true),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _messageController,
                      minLines: 3,
                      maxLines: 5,
                      maxLength: 240,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.newline,
                      decoration: const InputDecoration(
                        hintText: 'Describe the item, its condition, and your pickup location.',
                        alignLabelWithHint: true,
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Add a short message about your item.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed: _sending ? null : _submit,
                        child: _sending
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                ),
                              )
                            : const Text('Send offer'),
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _photoPicker(BuildContext context) {
    final bytes = _photoBytes;
    return Material(
      color: AppColors.lightPaper,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: _sending ? null : _pickPhoto,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 100),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              if (bytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    bytes,
                    width: 76,
                    height: 76,
                    fit: BoxFit.cover,
                  ),
                )
              else
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: AppColors.lightBlue,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.add_a_photo_outlined,
                    color: AppColors.violet,
                  ),
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      bytes == null ? 'Choose item photo' : 'Change photo',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: AppColors.violet,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_photoName != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        _photoName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: AppColors.gray),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.gray),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fieldLabel(
    BuildContext context,
    String label, {
    required bool isRequired,
  }) {
    return RichText(
      text: TextSpan(
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(color: AppColors.violet, fontWeight: FontWeight.w700),
        children: [
          TextSpan(text: label),
          if (isRequired)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: AppColors.error),
            ),
        ],
      ),
    );
  }

  String _uuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }
}
