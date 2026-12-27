import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const double _kmPerMile = 1.609344;
const double _litresPerImperialGallon = 4.54609;

// A currency the user can pick in Settings.
class CurrencyOption {
  final String name;
  final String symbol; // shown before amounts; empty means "no symbol"

  const CurrencyOption(this.name, this.symbol);
}

const List<CurrencyOption> currencyOptions = [
  CurrencyOption('Pound (£)', '£'),
  CurrencyOption('US dollar (\$)', '\$'),
  CurrencyOption('Euro (€)', '€'),
  CurrencyOption('Yen (¥)', '¥'),
  CurrencyOption('Rupee (₹)', '₹'),
  CurrencyOption('Krona / krone (kr)', 'kr'),
  CurrencyOption('Zloty (zł)', 'zł'),
  CurrencyOption('Swiss franc (CHF)', 'CHF'),
  CurrencyOption('No symbol', ''),
];

// A country or region, with the units and currency it usually uses.
class CountryOption {
  final String code; // what gets saved
  final String name;
  final bool imperial;
  final String currency;

  const CountryOption(this.code, this.name, this.imperial, this.currency);
}

const List<CountryOption> countryOptions = [
  CountryOption('uk', 'United Kingdom', true, '£'),
  CountryOption('eu', 'Europe', false, '€'),
  CountryOption('other', 'Other', false, ''),
];

// Holds the user's settings. Anything that listens to it is told when it
// changes, so the screens can redraw themselves.
class AppSettings extends ChangeNotifier {
  bool _imperial = false;
  bool get imperial => _imperial;

  String _currency = '£';
  String get currency => _currency;

  String _country = 'uk'; // the code of one of countryOptions
  String get country => _country;

  // MOT, vehicle tax and the insurance check only exist in the UK.
  bool get isUk => _country == 'uk';

  // True once the first start screens are finished.
  bool _setupDone = false;
  bool get setupDone => _setupDone;

  bool _notifications = false;
  bool get notifications => _notifications;

  // false: a receipt downloads when you open it. true: all download in sync.
  bool _attachmentsFullSync = false;
  bool get attachmentsFullSync => _attachmentsFullSync;

  // Look for a new version on GitHub once a day.
  bool _autoUpdateCheck = true;
  bool get autoUpdateCheck => _autoUpdateCheck;

  // Reads the saved settings from disk (called once when the app starts).
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _imperial = prefs.getBool('imperial') ?? false;
    _currency = prefs.getString('currency') ?? '£';
    _country = prefs.getString('country') ?? 'uk';
    _setupDone = prefs.getBool('setup_done') ?? false;
    _notifications = prefs.getBool('notifications') ?? false;
    _attachmentsFullSync = prefs.getBool('attachments_full_sync') ?? false;
    _autoUpdateCheck = prefs.getBool('auto_update_check') ?? true;
    notifyListeners();
  }

  Future<void> setImperial(bool value) async {
    _imperial = value;
    notifyListeners(); // redraw straight away
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('imperial', value);
  }

  Future<void> setNotifications(bool value) async {
    _notifications = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notifications', value);
  }

  Future<void> setCurrency(String symbol) async {
    _currency = symbol;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('currency', symbol);
  }

  // Changes the country only. Units and currency stay as they are.
  Future<void> setCountry(String code) async {
    _country = code;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('country', code);
  }

  // Changes the country and switches to its usual units and currency.
  // Used by the first start screens.
  Future<void> applyCountry(CountryOption option) async {
    await setCountry(option.code);
    await setImperial(option.imperial);
    await setCurrency(option.currency);
  }

  Future<void> setSetupDone(bool value) async {
    _setupDone = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('setup_done', value);
  }

  Future<void> setAttachmentsFullSync(bool value) async {
    _attachmentsFullSync = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('attachments_full_sync', value);
  }

  Future<void> setAutoUpdateCheck(bool value) async {
    _autoUpdateCheck = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('auto_update_check', value);
  }

  // e.g. "£12.50", "kr 12.50" or "12.50" (letters get a space after them)
  String formatMoney(double amount, {int decimals = 2}) {
    final needsSpace = RegExp(r'[A-Za-z]').hasMatch(_currency);
    return '$_currency${needsSpace ? ' ' : ''}${amount.toStringAsFixed(decimals)}';
  }

  // For form labels, e.g. " (£)" or an empty string.
  String get currencyLabel => _currency.isEmpty ? '' : ' ($_currency)';

  String get distanceUnit => _imperial ? 'mi' : 'km';
  String get consumptionUnit => _imperial ? 'MPG' : 'L/100km';

  // Stored kilometres -> whole number in the chosen unit.
  int displayDistance(int km) => _imperial ? (km / _kmPerMile).round() : km;

  // Whole number typed in the chosen unit -> kilometres for storage.
  int distanceFromDisplay(int value) =>
      _imperial ? (value * _kmPerMile).round() : value;

  // e.g. "12345 km" or "7670 mi"
  String formatDistance(int km) => '${displayDistance(km)} $distanceUnit';

  // Fuel consumption in the chosen unit, from litres used over km travelled.
  double consumption(double litres, int km) {
    if (_imperial) {
      final miles = km / _kmPerMile;
      final gallons = litres / _litresPerImperialGallon;
      return miles / gallons;
    }
    return litres / km * 100;
  }
}

// One shared copy that every screen can import and use.
final AppSettings settings = AppSettings();
