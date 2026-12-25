import 'package:material_ui/material_ui.dart';

import 'database.dart';
import 'models.dart';
import 'preference_sections.dart';
import 'settings.dart';
import 'settings_page.dart';
import 'sync_config.dart';
import 'vehicle_tab.dart';

enum _Step { welcome, country, units, vehicle, sync }

// The screens shown the first time the app is opened.
class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  _Step _step = _Step.welcome;
  bool _otherDevice = false; // "I already use this on another device"
  String? _country; // nothing is picked to begin with
  String? _addedVehicle; // name of the vehicle added here
  bool _syncReady = false; // server details have been saved
  String? _syncResult; // what we found after connecting to the server

  // The steps in order. Another device gets its vehicles from the server, so
  // it doesn't need the "add a vehicle" step.
  List<_Step> get _steps => [
    for (final step in _Step.values)
      if (step != _Step.vehicle || !_otherDevice) step,
  ];

  void _move(int by) =>
      setState(() => _step = _steps[_steps.indexOf(_step) + by]);
  void _next() => _move(1);
  void _back() => _move(-1);

  void _begin({required bool otherDevice}) {
    _otherDevice = otherDevice;
    _next();
  }

  Future<void> _pickCountry(CountryOption option) async {
    setState(() => _country = option.code);
    await settings.applyCountry(option);
  }

  // Leaves the start screens. The main page then appears by itself.
  Future<void> _finish() => settings.setSetupDone(true);

  Future<void> _addVehicle() async {
    final vehicle = await Navigator.push<Vehicle>(
      context,
      MaterialPageRoute(builder: (context) => const VehicleFormPage()),
    );
    if (vehicle == null) return; // pressed Back
    await AppDatabase.saveVehicle(vehicle);
    if (!mounted) return;
    _addedVehicle = vehicle.name;
    _next(); // on to the sync question
  }

  // Opens the sync settings, then checks what was set up there.
  Future<void> _setUpSync() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (context) => const SettingsPage(syncOnly: true),
      ),
    );
    final config = await SyncConfigStore.load();
    final vehicles = await AppDatabase.loadVehicles();
    if (!mounted) return;

    final ready = config.enabled && config.isComplete;
    String result;
    if (!ready) {
      result =
          'Sync is not set up yet. Press "Save & sync now" on the next '
          'screen to save your details, or skip this for now.';
    } else if (!_otherDevice) {
      result = 'Your server details are saved.';
    } else if (vehicles.isEmpty) {
      result =
          'No vehicles have arrived yet. Check the details and press '
          '"Save & sync now", or finish and sync later.';
    } else {
      result = 'Found: ${vehicles.map((v) => v.name).join(', ')}';
    }
    setState(() {
      _syncReady = ready;
      _syncResult = result;
    });
  }

  List<Widget> _content(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const gap = SizedBox(height: 16);

    switch (_step) {
      case _Step.welcome:
        return [
          const Icon(Icons.directions_car, size: 72),
          gap,
          Text(
            'Welcome to Vehicle Log',
            style: text.headlineSmall,
            textAlign: TextAlign.center,
          ),
          gap,
          const Text(
            'Keep track of fuel, maintenance and the dates that matter for '
            'your vehicles.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          FilledButton(
            onPressed: () => _begin(otherDevice: false),
            child: const Text('Start fresh'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _begin(otherDevice: true),
            child: const Text('I already use this on another device'),
          ),
        ];

      case _Step.country:
        return [
          Text('Where do you drive?', style: text.headlineSmall),
          gap,
          const Text('This picks your usual units and currency.'),
          gap,
          for (final option in countryOptions)
            ListTile(
              title: Text(option.name),
              selected: _country == option.code,
              trailing: _country == option.code
                  ? const Icon(Icons.check)
                  : null,
              onTap: () => _pickCountry(option),
            ),
          gap,
          FilledButton(
            onPressed: _country == null ? null : _next,
            child: const Text('Next'),
          ),
        ];

      case _Step.units:
        return [
          Text('Units and currency', style: text.headlineSmall),
          gap,
          const Text('You can change these later in Settings.'),
          const SizedBox(height: 24),
          const UnitsSection(),
          const SizedBox(height: 24),
          const CurrencySection(),
          const SizedBox(height: 24),
          FilledButton(onPressed: _next, child: const Text('Next')),
        ];

      case _Step.vehicle:
        final added = _addedVehicle;
        if (added != null) {
          // Came back to this step: don't add the same vehicle twice.
          return [
            Text('Vehicle added', style: text.headlineSmall),
            gap,
            Text('$added is saved. You can add more from the menu later.'),
            const SizedBox(height: 24),
            FilledButton(onPressed: _next, child: const Text('Next')),
          ];
        }
        return [
          Text('Add your first vehicle', style: text.headlineSmall),
          gap,
          const Text('Only a name is needed. You can fill in the rest later.'),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _addVehicle,
            child: const Text('Add vehicle'),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: _next, child: const Text('Skip for now')),
        ];

      case _Step.sync:
        return [
          Text(
            _otherDevice ? 'Connect to your server' : 'Set up sync?',
            style: text.headlineSmall,
          ),
          gap,
          Text(
            _otherDevice
                ? 'Enter the same server details as on your other device, then '
                      'press "Save & sync now" to bring your vehicles across.'
                : 'Sync keeps your vehicles the same on all your devices, '
                      'using a shared folder (SMB) on your own server or NAS. '
                      'The app works fine without it, and you can set it up '
                      'later in Settings.',
          ),
          const SizedBox(height: 24),
          if (_syncResult != null) ...[Text(_syncResult!), gap],
          if (_syncReady) ...[
            FilledButton(onPressed: _finish, child: const Text('Finish')),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _setUpSync,
              child: const Text('Change server details'),
            ),
          ] else ...[
            FilledButton(
              onPressed: _setUpSync,
              child: Text(
                _otherDevice ? 'Enter server details' : 'Set up sync',
              ),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: _finish, child: const Text('Skip for now')),
          ],
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = _step == _Step.welcome;

    // The phone's Back button goes back one step instead of closing the app.
    return PopScope(
      canPop: first,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: first ? null : AppBar(leading: BackButton(onPressed: _back)),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(24),
                children: _content(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
