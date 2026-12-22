import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../auth/domain/session.dart';
import '../../../auth/domain/shop.dart';
import '../../data/image_upload_client.dart';
import '../../data/inventory_repository.dart';
import '../../domain/inventory_logic.dart';
import '../../domain/tool_item.dart';
import '../providers/inventory_provider.dart';
import '../widgets/tool_photo.dart';

/// Add / edit tool (owner + manager). Photo is picked resized
/// (max 1280px, quality 75), uploaded via the ToolRent server to
/// ImgBB before saving; the tool doc stores the returned URLs.
class ToolFormScreen extends ConsumerStatefulWidget {
  const ToolFormScreen({super.key, required this.session, this.tool});

  final ShopSession session;

  /// Null = create.
  final ToolItem? tool;

  @override
  ConsumerState<ToolFormScreen> createState() => _ToolFormScreenState();
}

class _ToolFormScreenState extends ConsumerState<ToolFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final TextEditingController _name;
  late final TextEditingController _serial;
  late final TextEditingController _brand;
  late final TextEditingController _model;
  late final TextEditingController _rate;

  String? _categoryId;
  late ToolCondition _condition;
  late ToolStatus _status;

  /// Newly picked photo file (not yet uploaded).
  XFile? _pickedPhoto;

  /// Existing photo URLs; cleared when the user removes the photo.
  String? _photoUrl;
  String? _thumbUrl;
  bool _photoRemoved = false;

  bool _saving = false;
  String _savingLabel = 'Saving…';

  bool get _isEdit => widget.tool != null;

  @override
  void initState() {
    super.initState();
    final tool = widget.tool;
    _name = TextEditingController(text: tool?.name ?? '');
    _serial = TextEditingController(text: tool?.serialNumber ?? '');
    _brand = TextEditingController(text: tool?.brand ?? '');
    _model = TextEditingController(text: tool?.model ?? '');
    _rate = TextEditingController(
      text: tool == null
          ? ''
          : (tool.dailyRate == tool.dailyRate.roundToDouble()
                ? tool.dailyRate.toInt().toString()
                : tool.dailyRate.toString()),
    );
    _categoryId = tool?.categoryId;
    _condition = tool?.condition ?? ToolCondition.good;
    _status = tool?.status ?? ToolStatus.available;
    _photoUrl = tool?.photoUrl;
    _thumbUrl = tool?.thumbUrl;
  }

  @override
  void dispose() {
    _name.dispose();
    _serial.dispose();
    _brand.dispose();
    _model.dispose();
    _rate.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 75,
      );
      if (picked != null && mounted) {
        setState(() {
          _pickedPhoto = picked;
          _photoRemoved = false;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open the photo picker. Try again.'),
          ),
        );
      }
    }
  }

  Future<void> _save(List<ToolCategory> categories) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _savingLabel = _pickedPhoto != null ? 'Uploading photo…' : 'Saving…';
    });

    var photoUrl = _photoRemoved ? null : _photoUrl;
    var thumbUrl = _photoRemoved ? null : _thumbUrl;

    try {
      if (_pickedPhoto != null) {
        final bytes = await _pickedPhoto!.readAsBytes();
        final uploaded = await ref
            .read(imageUploadClientProvider)
            .uploadImage(
              imageBase64: base64Encode(bytes),
              name: _name.text.trim(),
            );
        photoUrl = uploaded.url;
        thumbUrl = uploaded.thumbUrl;
        if (mounted) setState(() => _savingLabel = 'Saving…');
      }

      final category = categories.where((c) => c.id == _categoryId).firstOrNull;
      final tool = ToolItem(
        id: widget.tool?.id ?? '',
        name: _name.text.trim(),
        serialNumber: _serial.text.trim(),
        brand: _brand.text.trim(),
        model: _model.text.trim(),
        categoryId: category?.id,
        categoryName: category?.name ?? '',
        dailyRate: parseDailyRate(_rate.text) ?? 0,
        condition: _condition,
        status: _status,
        photoUrl: photoUrl,
        thumbUrl: thumbUrl,
      );

      final repo = ref.read(inventoryRepositoryProvider);
      if (_isEdit) {
        await repo.updateTool(
          widget.session.shop.id,
          tool,
          updatedByName: widget.session.user.displayName,
          conditionChanged: widget.tool!.condition != _condition,
        );
      } else {
        await repo.createTool(
          widget.session.shop.id,
          tool,
          createdBy: widget.session.user.displayName,
        );
      }
      if (mounted) {
        Navigator.pop(context, _isEdit ? 'Tool updated.' : 'Tool added.');
      }
    } on ImageUploadException catch (e) {
      _showError(e.message);
    } on InventoryException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('Something went wrong. Try again.');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final shop = widget.session.shop;
    final showCategories = shop.hasFeature(ShopFeature.categories);
    final categories =
        ref.watch(categoriesProvider).value ?? const <ToolCategory>[];
    // If the saved category was deleted, fall back to none.
    final categoryValue = categories.any((c) => c.id == _categoryId)
        ? _categoryId
        : null;

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit Tool' : 'Add Tool')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _photoSection(context),
            const SizedBox(height: 20),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Tool name *',
                hintText: 'e.g. Angle Grinder 4 inch',
              ),
              textCapitalization: TextCapitalization.words,
              validator: validateToolName,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _rate,
              decoration: const InputDecoration(
                labelText: 'Daily rate (₹) *',
                prefixText: '₹ ',
                hintText: 'e.g. 300',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: validateDailyRate,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _brand,
              decoration: const InputDecoration(labelText: 'Brand'),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _model,
              decoration: const InputDecoration(labelText: 'Model'),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _serial,
              decoration: const InputDecoration(labelText: 'Serial number'),
            ),
            if (showCategories) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String?>(
                initialValue: categoryValue,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('No category'),
                  ),
                  for (final category in categories)
                    DropdownMenuItem<String?>(
                      value: category.id,
                      child: Text(
                        category.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _categoryId = value),
              ),
              if (categories.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'No categories yet — add them from More → Categories.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
            const SizedBox(height: 16),
            DropdownButtonFormField<ToolCondition>(
              initialValue: _condition,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Condition'),
              items: [
                for (final condition in ToolCondition.values)
                  DropdownMenuItem(
                    value: condition,
                    child: Text(condition.label),
                  ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _condition = value);
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<ToolStatus>(
              initialValue: _status,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Status'),
              items: [
                for (final status in ToolStatus.values)
                  DropdownMenuItem(value: status, child: Text(status.label)),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _status = value);
              },
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: _saving ? null : () => _save(categories),
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? _savingLabel : 'Save Tool'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _photoSection(BuildContext context) {
    final hasPhoto =
        _pickedPhoto != null || (!_photoRemoved && _photoUrl != null);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_pickedPhoto != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(_pickedPhoto!.path),
              width: 96,
              height: 96,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) =>
                  const ToolPhoto(url: null, size: 96),
            ),
          )
        else
          ToolPhoto(
            url: _photoRemoved ? null : (_thumbUrl ?? _photoUrl),
            size: 96,
          ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tool photo', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _pickPhoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Gallery'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _pickPhoto(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Camera'),
                  ),
                  if (hasPhoto)
                    TextButton.icon(
                      onPressed: _saving
                          ? null
                          : () => setState(() {
                              _pickedPhoto = null;
                              _photoRemoved = true;
                            }),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Remove'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
