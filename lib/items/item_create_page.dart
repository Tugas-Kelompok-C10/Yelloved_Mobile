import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';

import 'catalogue_api.dart';
import 'catalogue_filters.dart';
import 'catalogue_widgets.dart';

class ItemCreatePage extends StatefulWidget {
  const ItemCreatePage({super.key, required this.api, this.item});

  final CatalogueApi api;
  final CatalogueItemDetail? item;

  @override
  State<ItemCreatePage> createState() => _ItemCreatePageState();
}

class _ItemCreatePageState extends State<ItemCreatePage> {
  static const _maxPhotos = 5;
  static const _maxPhotoBytes = 5 * 1024 * 1024;
  static const _photoExtensions = ['jpg', 'jpeg', 'png', 'webp'];
  static final _decimal = RegExp(r'^(?:[0-9]+(?:\.[0-9]{0,2})?|\.[0-9]{1,2})$');
  static final _leadingZeros = RegExp(r'^0+');
  static const CatalogueFilter _statusFilter = (
    label: 'Status',
    options: {
      'available': 'Tersedia',
      'sold': 'Terjual',
      'unavailable': 'Tidak tersedia',
    },
  );

  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController();
  final _location = TextEditingController();
  final _choices = <String, String>{'listing_type': 'sale'};
  final _photos = <CatalogueUpload>[];
  bool _picking = false;
  bool _saving = false;
  String? _photoError;
  String? _submitError;

  bool get _isSale => _choices['listing_type'] == 'sale';
  bool get _canKeepPrice => widget.item?.listingType == 'sale';

  @override
  void initState() {
    super.initState();
    final detail = widget.item;
    if (detail == null) return;
    _title.text = detail.item.title;
    _description.text = detail.description;
    _location.text = detail.item.location;
    _choices.addAll({
      'category': detail.category,
      'condition': detail.condition,
      'listing_type': detail.listingType,
      'status': detail.status,
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _price.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _pickPhotos() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _picking = true;
      _photoError = null;
    });
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: _photoExtensions,
      );
      if (!mounted || files.isEmpty) return;
      if (_photos.length + files.length > _maxPhotos) {
        throw const FormatException('Pilih maksimal 5 foto untuk satu barang.');
      }

      final selected = <CatalogueUpload>[];
      for (final file in files) {
        if (!_photoExtensions.contains(file.extension?.toLowerCase())) {
          throw const FormatException('Gunakan foto JPG, PNG, atau WebP.');
        }
        final size = file.lengthSync();
        if (size != null && size > _maxPhotoBytes) {
          throw const FormatException('Ukuran setiap foto maksimal 5 MB.');
        }
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty || bytes.length > _maxPhotoBytes) {
          throw const FormatException(
            'Pilih foto yang bisa dibuka dan maksimal 5 MB.',
          );
        }
        selected.add((name: file.name, bytes: bytes));
      }
      if (mounted) setState(() => _photos.addAll(selected));
    } on FormatException catch (error) {
      if (mounted) setState(() => _photoError = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _photoError = 'Foto tidak bisa dibaca. Pilih kembali.');
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  String? _requiredText(String? value, int limit) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Wajib diisi.';
    return text.runes.length > limit ? 'Maksimal $limit karakter.' : null;
  }

  String _decimalPrice(String input) => input.trim().replaceAll(',', '.');

  String? _validatePrice(String? input) {
    final price = _decimalPrice(input ?? '');
    if (price.isEmpty) {
      return _canKeepPrice
          ? null
          : 'Harga wajib diisi untuk barang yang dijual.';
    }
    if (!_decimal.hasMatch(price)) {
      return 'Masukkan harga 0 atau lebih, maksimal 2 angka desimal.';
    }
    if (price.split('.').first.replaceFirst(_leadingZeros, '').length > 12) {
      return 'Maksimal 12 angka sebelum desimal.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_saving || _picking) return;
    FocusScope.of(context).unfocus();
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      await Scrollable.ensureVisible(invalid.first.context);
      return;
    }
    final authorization = AppSessionScope.of(context).authorizationHeader;
    if (authorization == null) {
      setState(() => _submitError = 'Masuk untuk menyimpan barang.');
      return;
    }

    setState(() {
      _saving = true;
      _submitError = null;
    });
    try {
      final price = _decimalPrice(_price.text);
      final fields = {
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'location': _location.text.trim(),
        ..._choices,
        if (_isSale && price.isNotEmpty) 'price': price,
      };
      final item = widget.item;
      if (item == null) {
        await widget.api.createItem(
          authorization: authorization,
          fields: fields,
          photos: _photos,
        );
        if (mounted) Navigator.pop(context, true);
      } else {
        final updated = await widget.api.updateItem(
          item.item.id,
          authorization: authorization,
          fields: fields,
          photos: _photos,
        );
        if (mounted) Navigator.pop(context, updated);
      }
    } on CatalogueWriteException catch (error) {
      if (mounted) setState(() => _submitError = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _submitError = 'Periksa koneksi, lalu coba simpan lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _choiceField(String field) {
    final filter = field == 'status' ? _statusFilter : catalogueFilters[field]!;
    return DropdownButtonFormField<String>(
      initialValue: _choices[field],
      decoration: InputDecoration(labelText: filter.label),
      isExpanded: true,
      items: [
        for (final option in filter.options.entries)
          DropdownMenuItem(value: option.key, child: Text(option.value)),
      ],
      onChanged: _saving
          ? null
          : (value) {
              if (value != null) setState(() => _choices[field] = value);
            },
      validator: (value) =>
          value == null ? 'Pilih ${filter.label.toLowerCase()}.' : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final item = widget.item;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(item == null ? 'Tambah barang' : 'Edit barang'),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Card(
                  margin: EdgeInsets.zero,
                  elevation: 0,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _title,
                            enabled: !_saving,
                            decoration: const InputDecoration(
                              labelText: 'Nama barang',
                            ),
                            textInputAction: TextInputAction.next,
                            validator: (value) => _requiredText(value, 200),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _description,
                            enabled: !_saving,
                            decoration: const InputDecoration(
                              labelText: 'Deskripsi',
                              alignLabelWithHint: true,
                            ),
                            minLines: 3,
                            maxLines: 6,
                            validator: (value) => _requiredText(value, 5000),
                          ),
                          for (final field in [
                            'category',
                            'condition',
                            'listing_type',
                            if (item != null) 'status',
                          ]) ...[
                            const SizedBox(height: 12),
                            _choiceField(field),
                          ],
                          if (_isSale) ...[
                            const SizedBox(height: 12),
                            if (_canKeepPrice) ...[
                              Text('Harga saat ini ${item!.item.price}'),
                              const SizedBox(height: 8),
                            ],
                            TextFormField(
                              controller: _price,
                              enabled: !_saving,
                              decoration: InputDecoration(
                                labelText: _canKeepPrice
                                    ? 'Harga baru (Rp)'
                                    : 'Harga (Rp)',
                                errorMaxLines: 2,
                                hintText: 'Contoh: 45000 atau 45000,50',
                                helperText: _canKeepPrice
                                    ? 'Boleh dikosongkan untuk mempertahankan harga.'
                                    : null,
                                helperMaxLines: 2,
                              ),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              textInputAction: TextInputAction.next,
                              validator: _validatePrice,
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _location,
                            enabled: !_saving,
                            decoration: const InputDecoration(
                              labelText: 'Lokasi',
                              hintText: 'Contoh: Kukusan, Depok',
                              helperText:
                                  'Cukup isi area, tanpa alamat rumah lengkap.',
                              helperMaxLines: 2,
                            ),
                            validator: (value) => _requiredText(value, 200),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'Foto barang',
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Opsional. Maksimal 5 foto JPG, PNG, atau WebP, masing-masing 5 MB.',
                            style: textTheme.bodySmall,
                          ),
                          if (item != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Foto baru akan mengganti galeri saat disimpan.',
                              style: textTheme.bodySmall,
                            ),
                            if (item.item.photoUrl case final photo?) ...[
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: SizedBox(
                                  width: 96,
                                  height: 72,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      AppSizes.radius / 2,
                                    ),
                                    child: CataloguePhoto(photoUrl: photo),
                                  ),
                                ),
                              ),
                            ],
                          ],
                          for (var index = 0; index < _photos.length; index++)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AppSizes.radius / 2,
                                ),
                                child: Image.memory(
                                  _photos[index].bytes,
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                  cacheWidth: 96,
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.image_not_supported_outlined,
                                  ),
                                ),
                              ),
                              title: Text(
                                _photos[index].name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: IconButton(
                                tooltip: 'Hapus foto ${_photos[index].name}',
                                icon: const Icon(Icons.close),
                                onPressed: _picking || _saving
                                    ? null
                                    : () => setState(() {
                                        _photos.removeAt(index);
                                        _photoError = null;
                                      }),
                              ),
                            ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed:
                                _picking ||
                                    _saving ||
                                    _photos.length == _maxPhotos
                                ? null
                                : _pickPhotos,
                            icon: const Icon(
                              Icons.add_photo_alternate_outlined,
                            ),
                            label: Text(
                              _picking
                                  ? 'Membaca foto…'
                                  : 'Pilih foto (${_photos.length}/$_maxPhotos)',
                            ),
                          ),
                          if (_photoError case final error?)
                            Text(
                              error,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          const SizedBox(height: 20),
                          if (_submitError case final error?) ...[
                            CatalogueMessage(
                              icon: Icons.error_outline,
                              title: 'Barang gagal disimpan.',
                              detail: error,
                            ),
                            const SizedBox(height: 12),
                          ],
                          FilledButton(
                            onPressed: _saving || _picking ? null : _submit,
                            child: Text(
                              _saving ? 'Menyimpan…' : 'Simpan barang',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
