import 'package:material_ui/material_ui.dart';

import 'settings.dart';

// Small pieces shared by the add/edit forms.

// Validator: the box must hold a number.
String? requiredNumber(String? value) {
  if (value == null || value.trim().isEmpty) return 'Required';
  if (double.tryParse(value) == null) return 'Enter a number';
  return null;
}

// Asks "are you sure?" and returns true if the person pressed Delete.
Future<bool> confirmDelete(BuildContext context, String title) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

// An odometer box's text as kilometres, ready to store (null if blank).
// If the text wasn't changed when editing, the original value is kept so
// unit rounding can't alter it.
int? odometerToKm({
  required String text,
  required String initialText,
  required int? original,
}) {
  final t = text.trim();
  if (t.isEmpty) return null;
  if (original != null && t == initialText) return original;
  return settings.distanceFromDisplay(int.parse(t));
}

// A tappable row that shows a date and lets you pick one. With [clearable]
// there is also a button to empty it again.
class DateField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool clearable;
  final DateTime? lastDate; // null means five years from now

  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.clearable = true,
    this.lastDate,
  });

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: value ?? now,
      firstDate: DateTime(2000),
      lastDate: lastDate ?? DateTime(now.year + 5, 12, 31),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final date = value;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(
        date == null ? 'Not set' : date.toIso8601String().split('T').first,
      ),
      trailing: (clearable && date != null)
          ? IconButton(
              icon: const Icon(Icons.clear),
              tooltip: 'Clear date',
              onPressed: () => onChanged(null),
            )
          : const Icon(Icons.calendar_today),
      onTap: () => _pick(context),
    );
  }
}
