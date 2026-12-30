
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/student.dart';
import '../../../core/services/profile_photo_service.dart';
import '../../../core/utils/contact_validators.dart';
import '../../../core/utils/ui_helpers.dart';

class StudentFormDialog extends StatefulWidget {
  const StudentFormDialog({super.key, this.student});

  final Student? student;

  @override
  State<StudentFormDialog> createState() => _StudentFormDialogState();
}

class _StudentFormDialogState extends State<StudentFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final ScrollController _scrollController = ScrollController();

  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _course;
  late final TextEditingController _totalFee;
  late final TextEditingController _paidFee;
  late final TextEditingController _photoUrl;

  Uint8List? _localPhotoBytes;
  bool _photoUploading = false;

  @override
  void initState() {
    super.initState();
    final student = widget.student;

    _name = TextEditingController(text: student?.name ?? '');
    _phone = TextEditingController(text: student?.phone ?? '');
    _email = TextEditingController(text: student?.email ?? '');
    _course = TextEditingController(text: student?.course ?? 'Car');
    _totalFee = TextEditingController(
      text: student?.totalFee.toString() ?? '0',
    );
    _paidFee = TextEditingController(
      text: student?.paidFee.toString() ?? '0',
    );
    _photoUrl = TextEditingController(text: student?.photoUrl ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _course.dispose();
    _totalFee.dispose();
    _paidFee.dispose();
    _photoUrl.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _uploadPhoto() async {
    if (_photoUploading) return;

    try {
      final bytes = await ProfilePhotoService.pickImageBytes();
      if (bytes == null || !mounted) return;

      setState(() {
        _localPhotoBytes = bytes;
        _photoUploading = true;
      });

      final url = await ProfilePhotoService.uploadBytes(
        bytes,
        folder: 'students',
        userId: widget.student?.id ??
            'pending-${DateTime.now().microsecondsSinceEpoch}',
      );

      if (!mounted) return;

      setState(() {
        _photoUrl.text = url;
        _photoUploading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Student photo uploaded successfully.')),
      );
    } catch (error) {
      if (!mounted) return;

      setState(() => _photoUploading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Photo upload failed: $error')),
      );
    }
  }

  Widget _photoPicker() {
    return SizedBox(
      width: 116,
      child: Column(
        children: [
          Container(
            width: 116,
            height: 104,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade400),
              borderRadius: BorderRadius.circular(10),
              color: Colors.grey.shade100,
            ),
            child: _localPhotoBytes != null
                ? Image.memory(
                    _localPhotoBytes!,
                    width: 116,
                    height: 104,
                    fit: BoxFit.cover,
                  )
                : _photoUrl.text.trim().isNotEmpty
                    ? Image.network(
                        _photoUrl.text.trim(),
                        width: 116,
                        height: 104,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.broken_image_outlined,
                          size: 36,
                        ),
                      )
                    : const Icon(
                        Icons.person_outline,
                        size: 42,
                        color: Colors.grey,
                      ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: 116,
            child: OutlinedButton(
              onPressed: _photoUploading ? null : _uploadPhoto,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 9,
                ),
              ),
              child: _photoUploading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(
                      'Add Photo',
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  void _save() {
    if (_photoUploading) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please wait for photo upload to finish.'),
        ),
      );
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    final total = double.tryParse(_totalFee.text.trim()) ?? 0;
    final paid = double.tryParse(_paidFee.text.trim()) ?? 0;

    if (paid > total) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paid fee cannot exceed total fee.'),
        ),
      );
      return;
    }

    Navigator.of(context).pop(
      Student(
        id: widget.student?.id ?? '',
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        email: _email.text.trim(),
        course: _course.text.trim(),
        totalFee: total,
        paidFee: paid,
        active: widget.student?.active ?? true,
        createdAt: widget.student?.createdAt,
        photoUrl: _photoUrl.text.trim(),
      ),
    );
  }

  KeyEventResult _handleScrollKey(
    FocusNode node,
    KeyEvent event,
  ) {
    if (event is! KeyDownEvent || !_scrollController.hasClients) {
      return KeyEventResult.ignored;
    }

    final position = _scrollController.position;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.arrowDown) {
      _scrollController.jumpTo(
        (position.pixels + 50).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowUp) {
      _scrollController.jumpTo(
        (position.pixels - 50).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.pageDown) {
      _scrollController.jumpTo(
        (position.pixels + position.viewportDimension).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.pageUp) {
      _scrollController.jumpTo(
        (position.pixels - position.viewportDimension).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.home) {
      _scrollController.jumpTo(position.minScrollExtent);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.end) {
      _scrollController.jumpTo(position.maxScrollExtent);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.student == null ? 'Add student' : 'Edit student',
      ),
      content: SizedBox(
        width: ResponsiveLayout.dialogWidth(context, 440),
        height: MediaQuery.sizeOf(context).height * 0.65,
        child: Focus(
          onKeyEvent: _handleScrollKey,
          child: Scrollbar(
            controller: _scrollController,
            thumbVisibility: true,
            trackVisibility: true,
            thickness: 10,
            radius: const Radius.circular(8),
            interactive: true,
            child: SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.only(right: 14),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              _field(_name, 'Full name'),
                              _field(
                                _phone,
                                'Phone number',
                                keyboard: TextInputType.phone,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        _photoPicker(),
                      ],
                    ),
                    _field(
                      _email,
                      widget.student == null
                          ? 'Email (used as login)'
                          : 'Email',
                      keyboard: TextInputType.emailAddress,
                    ),
                    _field(_course, 'Course'),
                    _field(
                      _totalFee,
                      'Total fee',
                      keyboard: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                    _field(
                      _paidFee,
                      'Paid fee',
                      keyboard: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType keyboard = TextInputType.text,
    bool required = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboard,
        decoration: InputDecoration(labelText: label),
        validator: (value) {
          if (required && (value == null || value.trim().isEmpty)) {
            return '$label is required.';
          }

          if (label.startsWith('Email')) {
            return ContactValidators.validateEmail(
              value,
              required: required,
            );
          }

          if (label.startsWith('Phone')) {
            return ContactValidators.validateUkMobile(value);
          }

          if ((label == 'Total fee' || label == 'Paid fee') &&
              value != null &&
              (double.tryParse(value) == null || double.parse(value) < 0)) {
            return 'Enter a valid non-negative amount.';
          }

          return null;
        },
      ),
    );
  }
}

