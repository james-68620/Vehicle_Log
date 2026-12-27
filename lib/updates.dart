import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'settings.dart';

const String _repo = 'james-68620/Vehicle_Log';
const String _latestUrl = 'https://api.github.com/repos/$_repo/releases/latest';
const String _downloadStart = 'https://github.com/$_repo/releases/download/';
const String _linuxInstallFolder = '/usr/lib/vehicle-log/'; // from the .deb
const Duration _checkEvery = Duration(days: 1);
const Duration _timeout = Duration(seconds: 20);

// A newer version found on GitHub.
class AppUpdate {
  final String version; // e.g. "0.4.0"
  final String notes;
  final Uri page; // the release page, for installing by hand

  // The installer for this device. No URL means there isn't one, so all we
  // can do is open the release page.
  final Uri? file;
  final int fileSize;
  final String? sha256Hex; // checksum worked out by GitHub

  const AppUpdate({
    required this.version,
    required this.notes,
    required this.page,
    this.file,
    this.fileSize = 0,
    this.sha256Hex,
  });
}

class UpdateService {
  UpdateService._();

  static bool _dialogOpen = false;

  static Future<String> currentVersion() async =>
      (await PackageInfo.fromPlatform()).version;

  // Asks GitHub for the latest release. Null means this app is up to date.
  static Future<AppUpdate?> check() async {
    final data = await _getJson(Uri.parse(_latestUrl));
    final tag = '${data['tag_name']}';
    final version = tag.startsWith('v') ? tag.substring(1) : tag;
    if (!isNewer(version, await currentVersion())) return null;

    Uri? file;
    var size = 0;
    String? checksum;
    final ending = await _installerEnding();
    final assets = data['assets'];
    if (ending != null && assets is List) {
      for (final asset in assets) {
        if (asset is! Map || !'${asset['name']}'.endsWith(ending)) continue;
        final url = '${asset['browser_download_url']}';
        if (!url.startsWith(_downloadStart)) continue; // only our own files
        file = Uri.parse(url);
        size = (asset['size'] as num?)?.toInt() ?? 0;
        final digest = '${asset['digest'] ?? ''}';
        if (digest.startsWith('sha256:')) checksum = digest.substring(7);
        break;
      }
    }

    return AppUpdate(
      version: version,
      notes: '${data['body'] ?? ''}'.trim(),
      page: Uri.parse('https://github.com/$_repo/releases/tag/$tag'),
      file: file,
      fileSize: size,
      sha256Hex: checksum,
    );
  }

  // Looks for an update at most once a day, and only speaks up if there is
  // one. Being offline is normal, so problems are ignored here.
  static Future<void> checkQuietly(BuildContext context) async {
    if (kDebugMode || !settings.autoUpdateCheck || _dialogOpen) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = DateTime.tryParse(prefs.getString('update_checked') ?? '');
      final now = DateTime.now();
      if (last != null && now.difference(last).abs() < _checkEvery) return;

      final update = await check();
      await prefs.setString('update_checked', now.toIso8601String());
      if (update == null || !context.mounted) return;

      // Don't interrupt someone who is filling in a form.
      if (ModalRoute.of(context)?.isCurrent != true) {
        await prefs.remove('update_checked'); // ask again next time
        return;
      }
      await showUpdate(context, update);
    } catch (e) {
      debugPrint('Update check failed: $e');
    }
  }

  static Future<void> showUpdate(BuildContext context, AppUpdate update) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => _UpdateDialog(update: update),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  // True if version [a] is higher than [b], e.g. 0.10.0 is higher than 0.9.2.
  static bool isNewer(String a, String b) {
    final x = _numbers(a);
    final y = _numbers(b);
    if (x == null || y == null) return false;
    for (var i = 0; i < 3; i++) {
      if (x[i] != y[i]) return x[i] > y[i];
    }
    return false;
  }

  static List<int>? _numbers(String version) {
    final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(version);
    if (match == null) return null;
    return [for (var i = 1; i <= 3; i++) int.parse(match.group(i)!)];
  }

  // How this device's installer file name ends, or null if it can't be
  // updated from inside the app.
  static Future<String?> _installerEnding() async {
    if (Platform.isAndroid) return '.apk';
    if (Platform.isLinux &&
        Platform.resolvedExecutable.startsWith(_linuxInstallFolder)) {
      final result = await Process.run('dpkg', ['--print-architecture']);
      final arch = '${result.stdout}'.trim();
      if (result.exitCode == 0 && arch.isNotEmpty) return '_$arch.deb';
    }
    return null;
  }

  static Future<Map<String, dynamic>> _getJson(Uri url) async {
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await client.getUrl(url).timeout(_timeout);
      request.headers.set('Accept', 'application/vnd.github+json');
      request.headers.set('User-Agent', 'VehicleLog');
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != 200) {
        throw 'GitHub answered with code ${response.statusCode}';
      }
      final text = await utf8.decodeStream(response).timeout(_timeout);
      return jsonDecode(text) as Map<String, dynamic>;
    } finally {
      client.close(force: true);
    }
  }

  // Downloads the installer and checks it arrived complete and unchanged.
  static Future<File> download(
    AppUpdate update,
    void Function(double progress) onProgress,
  ) async {
    final base = await getApplicationCacheDirectory();
    final dir = Directory(p.join(base.path, 'updates'));
    if (await dir.exists()) await dir.delete(recursive: true); // old ones
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, update.file!.pathSegments.last));

    final client = HttpClient()..connectionTimeout = _timeout;
    final sink = file.openWrite();
    try {
      final request = await client.getUrl(update.file!).timeout(_timeout);
      request.headers.set('User-Agent', 'VehicleLog');
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != 200) {
        throw 'GitHub answered with code ${response.statusCode}';
      }
      var received = 0;
      await for (final chunk in response.timeout(_timeout)) {
        sink.add(chunk);
        received += chunk.length;
        if (update.fileSize > 0) onProgress(received / update.fileSize);
      }
      await sink.flush();
      await sink.close();

      if (update.fileSize > 0 && await file.length() != update.fileSize) {
        throw 'The download did not finish properly. Please try again.';
      }
      final expected = update.sha256Hex;
      if (expected != null) {
        final actual = await sha256.bind(file.openRead()).first;
        if ('$actual' != expected.toLowerCase()) {
          throw 'The downloaded file does not match the one on GitHub, so it '
              'was not installed.';
        }
      }
      return file;
    } catch (_) {
      try {
        await sink.close();
      } catch (_) {}
      if (await file.exists()) await file.delete();
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  // Starts the installer. Returns a message to show afterwards.
  static Future<String> install(File file) async {
    if (Platform.isAndroid) {
      final result = await OpenFilex.open(
        file.path,
        type: 'application/vnd.android.package-archive',
      );
      if (result.type != ResultType.done) {
        throw 'Could not open the installer: ${result.message}';
      }
      return 'Follow the steps from Android to finish. If it asks, allow '
          'Vehicle Log to install apps, then try again.';
    }

    // Linux: pkexec asks for the password in the desktop's own window.
    final ProcessResult result;
    try {
      result = await Process.run('pkexec', [
        'apt-get',
        'install',
        '-y',
        file.path,
      ]);
    } on ProcessException {
      throw 'This computer has no "pkexec" to ask for your password. Open the '
          'release page and install the .deb by hand.';
    }
    if (result.exitCode == 126 || result.exitCode == 127) {
      throw 'The password was not entered, so nothing was installed.';
    }
    if (result.exitCode != 0) {
      final lines = '${result.stderr}'.trim().split('\n');
      throw 'The install failed: ${lines.last}';
    }
    return 'Installed. Close Vehicle Log and open it again to use the new '
        'version.';
  }
}

// Shows what is new, then downloads and installs it.
class _UpdateDialog extends StatefulWidget {
  final AppUpdate update;

  const _UpdateDialog({required this.update});

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _busy = false;
  double? _progress; // null while installing
  String? _message;
  bool _done = false;

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _progress = 0;
      _message = null;
    });
    String message;
    var done = false;
    try {
      final file = await UpdateService.download(widget.update, (value) {
        if (mounted) setState(() => _progress = value.clamp(0, 1));
      });
      if (mounted) setState(() => _progress = null);
      message = await UpdateService.install(file);
      done = Platform.isLinux; // Android may still need another try
    } on TimeoutException {
      message = 'The download stopped. Check your connection and try again.';
    } on SocketException {
      message = 'Could not reach GitHub. Check your connection and try again.';
    } catch (e) {
      message = '$e';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
      _done = done;
    });
  }

  Future<void> _openPage() async {
    try {
      await launchUrl(widget.update.page, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Could not open ${widget.update.page}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = widget.update;
    final canInstall = update.file != null;

    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text('Version ${update.version} is available'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (update.notes.isNotEmpty) Text(update.notes),
              if (_busy) ...[
                const SizedBox(height: 16),
                Text(_progress == null ? 'Installing...' : 'Downloading...'),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: _progress),
              ],
              if (_message != null) ...[
                const SizedBox(height: 16),
                Text(_message!),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(_done ? 'Close' : 'Later'),
          ),
          if (!_done) ...[
            TextButton(
              onPressed: _busy ? null : _openPage,
              child: const Text('Release page'),
            ),
            if (canInstall)
              FilledButton(
                onPressed: _busy ? null : _start,
                child: const Text('Update now'),
              ),
          ],
        ],
      ),
    );
  }
}

// The "Updates" part of the Settings page.
class UpdatesSection extends StatefulWidget {
  const UpdatesSection({super.key});

  @override
  State<UpdatesSection> createState() => _UpdatesSectionState();
}

class _UpdatesSectionState extends State<UpdatesSection> {
  String _version = '';
  String? _status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final version = await UpdateService.currentVersion();
    if (mounted) setState(() => _version = version);
  }

  Future<void> _checkNow() async {
    setState(() {
      _busy = true;
      _status = null;
    });
    AppUpdate? update;
    String? status;
    try {
      update = await UpdateService.check();
      if (update == null) status = 'You have the latest version.';
    } catch (e) {
      debugPrint('Update check failed: $e');
      status = 'Could not check for updates. Are you online?';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = status;
    });
    if (update != null) await UpdateService.showUpdate(context, update);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Updates', style: Theme.of(context).textTheme.titleMedium),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Check for updates'),
            subtitle: const Text(
              'Asks GitHub once a day if there is a new version. None of your '
              'vehicle data is sent.',
            ),
            value: settings.autoUpdateCheck,
            onChanged: settings.setAutoUpdateCheck,
          ),
          Text('This is version $_version'),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _busy ? null : _checkNow,
            child: Text(_busy ? 'Checking...' : 'Check now'),
          ),
          if (_status != null) ...[const SizedBox(height: 8), Text(_status!)],
        ],
      ),
    );
  }
}
