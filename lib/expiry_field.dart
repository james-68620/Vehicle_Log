import 'package:material_ui/material_ui.dart';

// Works out when an MOT, vehicle tax or insurance runs out from the date it
// was done or renewed (UK rules).

enum ExpiryKind { mot, tax, insurance }

// Adds whole months to a date (or takes them away if negative). A day that
// doesn't exist becomes the last of the month, e.g. 31 Jan + 1 = 28 Feb.
DateTime _addMonths(DateTime date, int months) {
  final lastDay = DateTime(date.year, date.month + months + 1, 0).day;
  final day = date.day > lastDay ? lastDay : date.day;
  return DateTime(date.year, date.month + months, day);
}

DateTime _addDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

// True if [done] is within the last month (minus a day) before [current] runs
// out. Renewing then keeps the old date, just a year (or 6 months) later.
bool _renewedEarly(DateTime done, DateTime? current) {
  if (current == null) return false;
  final earliest = _addDays(_addMonths(current, -1), 1);
  return !done.isBefore(earliest) && !done.isAfter(current);
}

DateTime _expiryFrom(
  ExpiryKind kind,
  DateTime done,
  int months,
  DateTime? current,
) {
  switch (kind) {
    case ExpiryKind.mot:
      if (_renewedEarly(done, current)) return _addMonths(current!, months);
      return _addDays(_addMonths(done, months), -1);
    case ExpiryKind.tax:
      if (_renewedEarly(done, current)) return _addMonths(current!, months);
      // Tax is paid in whole months, so it counts from the 1st.
      return _addMonths(DateTime(done.year, done.month), months);
    case ExpiryKind.insurance:
      return _addDays(_addMonths(done, months), -1); // last day of cover
  }
}

String _format(DateTime date) => date.toIso8601String().split('T').first;

// One line in the "how do you want to enter it?" menu. No months means the
// person types the expiry date themselves.
class _Choice {
  final String label;
  final int? months;

  const _Choice(this.label, this.months);
}

const Map<ExpiryKind, List<_Choice>> _choices = {
  ExpiryKind.mot: [
    _Choice('Enter the date it passed', 12),
    _Choice('Enter the expiry date', null),
  ],
  ExpiryKind.tax: [
    _Choice('Enter the date I taxed it (12 months)', 12),
    _Choice('Enter the date I taxed it (6 months)', 6),
    _Choice('Enter the due date', null),
  ],
  ExpiryKind.insurance: [
    _Choice('Enter the date the policy started (12 months)', 12),
    _Choice('Enter the last day of cover', null),
  ],
};

// A form row for an expiry date. Tap it to enter the date something was done
// and have the expiry worked out, or to enter the expiry date itself.
class ExpiryField extends StatefulWidget {
  final ExpiryKind kind;
  final String label;
  final DateTime? value; // the expiry date
  final DateTime? saved; // the expiry date before this edit
  final ValueChanged<DateTime?> onChanged;

  const ExpiryField({
    super.key,
    required this.kind,
    required this.label,
    required this.value,
    required this.saved,
    required this.onChanged,
  });

  @override
  State<ExpiryField> createState() => _ExpiryFieldState();
}

class _ExpiryFieldState extends State<ExpiryField> {
  String? _note; // how the date was worked out

  Future<void> _edit() async {
    final choice = await showDialog<_Choice>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(widget.label),
        children: [
          for (final choice in _choices[widget.kind]!)
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              onPressed: () => Navigator.pop(context, choice),
              child: Text(choice.label),
            ),
        ],
      ),
    );
    if (choice == null || !mounted) return;

    final now = DateTime.now();
    final months = choice.months;

    if (months == null) {
      final picked = await showDatePicker(
        context: context,
        initialDate: widget.value ?? now,
        firstDate: DateTime(2000),
        lastDate: DateTime(now.year + 5, 12, 31),
      );
      if (picked == null || !mounted) return;
      setState(() => _note = null);
      widget.onChanged(picked);
      return;
    }

    final done = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(2000),
      // A new policy is often bought before it starts.
      lastDate: widget.kind == ExpiryKind.insurance ? _addDays(now, 90) : now,
    );
    if (done == null || !mounted) return;

    // If the date was cleared first, there is no old date to carry on from.
    final current = widget.value == null ? null : widget.saved;
    final keepsDate =
        widget.kind != ExpiryKind.insurance && _renewedEarly(done, current);
    setState(() {
      _note = keepsDate
          ? 'Renewed early on ${_format(done)}, so it runs on from the old date'
          : 'Worked out from ${_format(done)}';
    });
    widget.onChanged(_expiryFrom(widget.kind, done, months, current));
  }

  void _clear() {
    setState(() => _note = null);
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    final date = widget.value;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(widget.label),
      subtitle: Text(
        date == null
            ? 'Not set'
            : '${_format(date)}${_note == null ? '' : '\n$_note'}',
      ),
      trailing: date == null
          ? const Icon(Icons.calendar_today)
          : IconButton(
              icon: const Icon(Icons.clear),
              tooltip: 'Clear date',
              onPressed: _clear,
            ),
      onTap: _edit,
    );
  }
}
