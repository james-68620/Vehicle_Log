import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'database.dart';
import 'expiry_field.dart';
import 'form_helpers.dart';
import 'models.dart';
import 'reminders.dart';
import 'settings.dart';

// The official page for checking your own vehicle is insured (UK).
final Uri _insuranceCheckUrl = Uri.parse(
  'https://checkyourvehicle.org.uk/checkyourvehicle',
);

// The "Details" tab: shows everything we know about one vehicle.
class VehicleTab extends StatefulWidget {
  final Vehicle vehicle;
  final VoidCallback onEdit; // called when "Edit details" is pressed

  const VehicleTab({super.key, required this.vehicle, required this.onEdit});

  @override
  State<VehicleTab> createState() => _VehicleTabState();
}

class _VehicleTabState extends State<VehicleTab> {
  int? _latestOdometer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final latest = await AppDatabase.latestOdometer(widget.vehicle.id);
    if (!mounted) return;
    setState(() => _latestOdometer = latest);
  }

  // The higher of the saved mileage and the highest logged reading (in km).
  int? get _currentMileage {
    final stored = widget.vehicle.mileage;
    final latest = _latestOdometer;
    if (stored == null) return latest;
    if (latest == null) return stored;
    return stored > latest ? stored : latest;
  }

  // Opens the insurance check page in the web browser.
  Future<void> _openInsuranceCheck() async {
    var opened = false;
    try {
      opened = await launchUrl(
        _insuranceCheckUrl,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // Handled below, the same as "not opened".
    }
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not open $_insuranceCheckUrl')),
    );
  }

  // One titled card. Leave the title out if the content has its own.
  Widget _card(BuildContext context, {String? title, required Widget child}) {
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          child,
        ],
      ),
    );
  }

  // The "Advanced details" drop-down. Only shows what has been filled in.
  Widget _advancedDetails(Vehicle v) {
    final cc = v.engineCc;
    final rows = [
      if (v.vin != null) _row(Icons.fingerprint, 'VIN', v.vin),
      if (v.engineCode != null)
        _row(Icons.qr_code, 'Engine code', v.engineCode),
      if (cc != null)
        _row(
          Icons.straighten,
          'Engine size',
          '$cc cc (${(cc / 1000).toStringAsFixed(1)} L)',
        ),
      if (v.driveType != null)
        _row(
          Icons.tire_repair,
          'Driven wheels',
          driveTypeLabels[v.driveType] ?? v.driveType,
        ),
      if (v.engineOil != null)
        _row(Icons.oil_barrel, 'Engine oil', v.engineOil),
      if (v.gearboxOil != null)
        _row(Icons.settings, 'Gearbox oil', v.gearboxOil),
      if (v.coolant != null) _row(Icons.ac_unit, 'Coolant', v.coolant),
    ];
    return ExpansionTile(
      title: Text(
        'Advanced details',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      shape: const Border(), // no lines above and below when open
      children: rows.isEmpty
          ? const [
              ListTile(
                title: Text('Nothing added yet'),
                subtitle: Text('Press "Edit details" to fill these in.'),
              ),
            ]
          : rows,
    );
  }

  Widget _row(IconData icon, String label, String? value) {
    return ListTile(
      leading: Icon(icon),
      title: Text(value ?? 'Not set'),
      subtitle: Text(label),
    );
  }

  // A date row with a countdown, e.g. for the MOT or the tax.
  Widget _dueRow(
    BuildContext context,
    IconData icon,
    String label,
    DateTime? date, {
    String pastWord = 'Expired', // e.g. "Expired 3 days ago"
  }) {
    if (date == null) return _row(icon, label, null);

    final now = DateTime.now();
    // Compare as UTC dates so daylight-saving changes can't skew the count.
    final days = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    final count = days.abs() == 1 ? '1 day' : '${days.abs()} days';

    String status;
    Color? colour;
    if (days < 0) {
      status = '$pastWord $count ago';
      colour = Theme.of(context).colorScheme.error;
    } else if (days == 0) {
      status = 'Due today';
      colour = Colors.orange;
    } else {
      status = 'Due in $count';
      if (days <= 30) colour = Colors.orange;
    }

    return ListTile(
      leading: Icon(icon),
      title: Text(date.toIso8601String().split('T').first),
      subtitle: Text(
        '$label  •  $status',
        style: colour == null ? null : TextStyle(color: colour),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.vehicle;
    final mileage = _currentMileage;

    // Redraws when the units or country setting changes.
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => ListView(
        children: [
          _card(
            context,
            title: 'Vehicle',
            child: Column(
              children: [
                _row(Icons.pin, 'Registration', v.regNumber),
                _row(Icons.directions_car, 'Make', v.make),
                _row(Icons.directions_car_outlined, 'Model', v.model),
                _row(Icons.calendar_month, 'Year', v.year?.toString()),
                _row(
                  Icons.local_gas_station,
                  'Fuel tank capacity',
                  v.tankCapacity == null ? null : '${v.tankCapacity} L',
                ),
                _row(
                  Icons.speed,
                  'Current mileage',
                  mileage == null ? null : settings.formatDistance(mileage),
                ),
              ],
            ),
          ),
          _card(context, child: _advancedDetails(v)),
          if (settings.isUk)
            _card(
              context,
              title: 'MOT and tax',
              child: Column(
                children: [
                  _dueRow(context, Icons.event, 'MOT expires', v.motDate),
                  _dueRow(context, Icons.receipt_long, 'Tax due', v.taxDate),
                ],
              ),
            ),
          _card(
            context,
            title: 'Insurance',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _dueRow(
                  context,
                  Icons.shield_outlined,
                  'Cover ends',
                  v.insuranceDate,
                  pastWord: 'Ended',
                ),
                _row(Icons.business, 'Insurer', v.insurer),
                if (v.policyNumber != null)
                  _row(Icons.tag, 'Policy number', v.policyNumber),
                if (settings.isUk)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: OutlinedButton.icon(
                      onPressed: _openInsuranceCheck,
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Check insurance'),
                    ),
                  ),
              ],
            ),
          ),
          _card(
            context,
            child: RemindersSection(vehicle: v, currentMileage: mileage),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: widget.onEdit,
              icon: const Icon(Icons.edit),
              label: const Text('Edit details'),
            ),
          ),
        ],
      ),
    );
  }
}

// A full-page form for adding or editing a vehicle.
class VehicleFormPage extends StatefulWidget {
  final Vehicle? existing; // null means "adding a new vehicle"

  const VehicleFormPage({super.key, this.existing});

  @override
  State<VehicleFormPage> createState() => _VehicleFormPageState();
}

class _VehicleFormPageState extends State<VehicleFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _regController;
  late final TextEditingController _makeController;
  late final TextEditingController _modelController;
  late final TextEditingController _yearController;
  late final TextEditingController _tankController;
  late final TextEditingController _mileageController;
  late final TextEditingController _insurerController;
  late final TextEditingController _policyController;
  late final TextEditingController _vinController;
  late final TextEditingController _engineCodeController;
  late final TextEditingController _engineCcController;
  late final TextEditingController _engineOilController;
  late final TextEditingController _gearboxOilController;
  late final TextEditingController _coolantController;
  late final String _initialMileage;
  DateTime? _motDate;
  DateTime? _taxDate;
  DateTime? _insuranceDate;
  String _driveType = ''; // empty means "not set"

  @override
  void initState() {
    super.initState();
    final v = widget.existing;
    final mileageKm = v?.mileage;
    _initialMileage = mileageKm == null
        ? ''
        : settings.displayDistance(mileageKm).toString();

    _nameController = TextEditingController(text: v?.name);
    _regController = TextEditingController(text: v?.regNumber);
    _makeController = TextEditingController(text: v?.make);
    _modelController = TextEditingController(text: v?.model);
    _yearController = TextEditingController(text: v?.year?.toString());
    _tankController = TextEditingController(text: v?.tankCapacity?.toString());
    _mileageController = TextEditingController(text: _initialMileage);
    _insurerController = TextEditingController(text: v?.insurer);
    _policyController = TextEditingController(text: v?.policyNumber);
    _vinController = TextEditingController(text: v?.vin);
    _engineCodeController = TextEditingController(text: v?.engineCode);
    _engineCcController = TextEditingController(text: v?.engineCc?.toString());
    _engineOilController = TextEditingController(text: v?.engineOil);
    _gearboxOilController = TextEditingController(text: v?.gearboxOil);
    _coolantController = TextEditingController(text: v?.coolant);
    _driveType = v?.driveType ?? '';
    _motDate = v?.motDate;
    _taxDate = v?.taxDate;
    _insuranceDate = v?.insuranceDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _regController.dispose();
    _makeController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    _tankController.dispose();
    _mileageController.dispose();
    _insurerController.dispose();
    _policyController.dispose();
    _vinController.dispose();
    _engineCodeController.dispose();
    _engineCcController.dispose();
    _engineOilController.dispose();
    _gearboxOilController.dispose();
    _coolantController.dispose();
    super.dispose();
  }

  // Returns the trimmed text, or null if the box is empty.
  String? _textOrNull(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : text;
  }

  // The mileage in km, ready to store (null if left blank). If the text
  // wasn't changed when editing, keep the original value.
  int? _mileageKm() => odometerToKm(
    text: _mileageController.text,
    initialText: _initialMileage,
    original: widget.existing?.mileage,
  );

  // The "Advanced details" drop-down in the form.
  Widget _advancedFields() {
    return ExpansionTile(
      title: const Text('Advanced details (optional)'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      shape: const Border(),
      children: [
        TextFormField(
          controller: _vinController,
          decoration: const InputDecoration(
            labelText: 'VIN',
            helperText: 'Usually 17 characters. Synced as plain text',
          ),
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          enableSuggestions: false,
        ),
        TextFormField(
          controller: _engineCodeController,
          decoration: const InputDecoration(labelText: 'Engine code'),
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          enableSuggestions: false,
        ),
        TextFormField(
          controller: _engineCcController,
          decoration: const InputDecoration(
            labelText: 'Engine size in cc',
            helperText: 'e.g. 1598 for a 1.6 litre engine',
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(5),
          ],
        ),
        DropdownButtonFormField<String>(
          initialValue: _driveType,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Driven wheels'),
          items: [
            const DropdownMenuItem(value: '', child: Text('Not set')),
            for (final type in driveTypeLabels.entries)
              DropdownMenuItem(value: type.key, child: Text(type.value)),
            // A type added by a newer version of the app: keep it.
            if (_driveType.isNotEmpty &&
                !driveTypeLabels.containsKey(_driveType))
              DropdownMenuItem(value: _driveType, child: Text(_driveType)),
          ],
          onChanged: (value) => setState(() => _driveType = value ?? ''),
        ),
        TextFormField(
          controller: _engineOilController,
          decoration: const InputDecoration(
            labelText: 'Engine oil type',
            helperText: 'e.g. 5W-30 fully synthetic',
          ),
        ),
        TextFormField(
          controller: _gearboxOilController,
          decoration: const InputDecoration(
            labelText: 'Gearbox oil type',
            helperText: 'e.g. 75W-90',
          ),
        ),
        TextFormField(
          controller: _coolantController,
          decoration: const InputDecoration(
            labelText: 'Coolant type',
            helperText: 'e.g. G12 or OAT',
          ),
        ),
      ],
    );
  }

  void _save() {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Check the boxes marked in red, then save again'),
        ),
      );
      return;
    }

    final vehicle = Vehicle(
      id: widget.existing?.id, // keep the same id when editing
      name: _nameController.text.trim(),
      regNumber: _textOrNull(_regController)?.toUpperCase(),
      make: _textOrNull(_makeController),
      model: _textOrNull(_modelController),
      year: int.tryParse(_yearController.text.trim()),
      tankCapacity: double.tryParse(_tankController.text.trim()),
      mileage: _mileageKm(),
      motDate: _motDate,
      taxDate: _taxDate,
      insuranceDate: _insuranceDate,
      insurer: _textOrNull(_insurerController),
      policyNumber: _textOrNull(_policyController),
      vin: _textOrNull(_vinController)?.toUpperCase(),
      engineCode: _textOrNull(_engineCodeController)?.toUpperCase(),
      engineCc: int.tryParse(_engineCcController.text),
      engineOil: _textOrNull(_engineOilController),
      gearboxOil: _textOrNull(_gearboxOilController),
      coolant: _textOrNull(_coolantController),
      driveType: _driveType.isEmpty ? null : _driveType,
    );
    Navigator.pop(context, vehicle); // send the vehicle back
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;

    return Scaffold(
      appBar: AppBar(title: Text(isEditing ? 'Edit vehicle' : 'Add vehicle')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          // Not a ListView: that drops boxes that are scrolled out of view, so
          // a missing name could go unnoticed when saving.
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    helperText: 'Shown in the title bar, e.g. "Family car"',
                  ),
                  textCapitalization: TextCapitalization.words,
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? 'Required'
                      : null,
                ),
                TextFormField(
                  controller: _regController,
                  decoration: const InputDecoration(
                    labelText: 'Registration (optional)',
                  ),
                  textCapitalization: TextCapitalization.characters,
                ),
                TextFormField(
                  controller: _makeController,
                  decoration: const InputDecoration(
                    labelText: 'Make (optional)',
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                TextFormField(
                  controller: _modelController,
                  decoration: const InputDecoration(
                    labelText: 'Model (optional)',
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                TextFormField(
                  controller: _yearController,
                  decoration: const InputDecoration(
                    labelText: 'Year (optional)',
                  ),
                  keyboardType: TextInputType.number,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return null;
                    final year = int.tryParse(value.trim());
                    if (year == null ||
                        year < 1886 ||
                        year > DateTime.now().year + 1) {
                      return 'Enter a valid year';
                    }
                    return null;
                  },
                ),
                TextFormField(
                  controller: _tankController,
                  decoration: const InputDecoration(
                    labelText: 'Fuel tank capacity in litres (optional)',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return null;
                    final litres = double.tryParse(value.trim());
                    if (litres == null) return 'Enter a number';
                    if (litres <= 0) return 'Must be more than 0';
                    return null;
                  },
                ),
                TextFormField(
                  controller: _mileageController,
                  decoration: InputDecoration(
                    labelText: 'Mileage in ${settings.distanceUnit} (optional)',
                    helperText:
                        'The app also uses the highest reading from your logs',
                  ),
                  keyboardType: TextInputType.number,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return null;
                    final reading = int.tryParse(value.trim());
                    if (reading == null || reading < 0) {
                      return 'Whole numbers only';
                    }
                    return null;
                  },
                ),
                // Hidden outside the UK, but any saved dates are kept.
                if (settings.isUk)
                  ExpiryField(
                    kind: ExpiryKind.mot,
                    label: 'MOT expires (optional)',
                    value: _motDate,
                    saved: widget.existing?.motDate,
                    onChanged: (date) => setState(() => _motDate = date),
                  ),
                if (settings.isUk)
                  ExpiryField(
                    kind: ExpiryKind.tax,
                    label: 'Tax due (optional)',
                    value: _taxDate,
                    saved: widget.existing?.taxDate,
                    onChanged: (date) => setState(() => _taxDate = date),
                  ),
                ExpiryField(
                  kind: ExpiryKind.insurance,
                  label: 'Insurance cover ends (optional)',
                  value: _insuranceDate,
                  saved: widget.existing?.insuranceDate,
                  onChanged: (date) => setState(() => _insuranceDate = date),
                ),
                TextFormField(
                  controller: _insurerController,
                  decoration: const InputDecoration(
                    labelText: 'Insurer (optional)',
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                TextFormField(
                  controller: _policyController,
                  decoration: const InputDecoration(
                    labelText: 'Policy number (optional)',
                    helperText: 'Saved and synced as plain text',
                  ),
                  autocorrect: false,
                  enableSuggestions: false,
                ),
                const SizedBox(height: 8),
                _advancedFields(),
                const SizedBox(height: 24),
                FilledButton(onPressed: _save, child: const Text('Save')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
