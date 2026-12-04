import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/precis_search.dart';
import 'models/figure.dart';

/// Where the downloaded précis passages are kept on the phone, so Ustaad can
/// answer offline. Readable only by this app.
abstract interface class PrecisPackStore {
  Future<List<PrecisPassage>?> load();
  Future<void> save(List<PrecisPassage> passages);
  Future<List<PrecisFigure>> loadFigures();
  Future<void> saveFigures(List<PrecisFigure> figures);
  Future<void> clear();
}

class FilePrecisPackStore implements PrecisPackStore {
  Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/precis_pack.json');

  @override
  Future<List<PrecisPassage>?> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return null;
      final data = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      return [for (final p in data['passages'] as List) PrecisPassage.fromJson(p as Map<String, dynamic>)];
    } catch (_) {
      return null; // a corrupt pack is simply downloaded again
    }
  }

  @override
  Future<void> save(List<PrecisPassage> passages) async {
    final f = await _file();
    await f.writeAsString(jsonEncode({
      'saved_at': DateTime.now().toIso8601String(),
      'passages': [for (final p in passages) p.toJson()],
    }));
  }

  Future<File> _figuresFile() async =>
      File('${(await getApplicationSupportDirectory()).path}/precis_figures.json');

  @override
  Future<List<PrecisFigure>> loadFigures() async {
    try {
      final f = await _figuresFile();
      if (!await f.exists()) return const [];
      return [for (final j in jsonDecode(await f.readAsString()) as List) PrecisFigure.fromJson(j as Map<String, dynamic>)];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveFigures(List<PrecisFigure> figures) async =>
      (await _figuresFile()).writeAsString(jsonEncode([for (final f in figures) f.toJson()]));

  @override
  Future<void> clear() async {
    for (final f in [await _file(), await _figuresFile()]) {
      if (await f.exists()) await f.delete();
    }
  }
}

/// In-memory store for tests and sample mode.
class MemoryPrecisPackStore implements PrecisPackStore {
  List<PrecisPassage>? saved;
  List<PrecisFigure> savedFigures = const [];

  @override
  Future<List<PrecisFigure>> loadFigures() async => savedFigures;

  @override
  Future<void> saveFigures(List<PrecisFigure> figures) async => savedFigures = List.of(figures);

  @override
  Future<List<PrecisPassage>?> load() async => saved;

  @override
  Future<void> save(List<PrecisPassage> passages) async => saved = List.of(passages);

  @override
  Future<void> clear() async {
    saved = null;
    savedFigures = const [];
  }
}

/// Précis pictures saved on the phone the first time a chapter shows them,
/// so they work offline afterwards. Keyed by their storage path.
abstract interface class FigureFileStore {
  Future<Set<String>> list();
  Future<Uint8List?> read(String path);
  Future<void> write(String path, Uint8List bytes);
  Future<void> clear();
}

class DiskFigureFileStore implements FigureFileStore {
  Future<Directory> _dir() async {
    final d = Directory('${(await getApplicationSupportDirectory()).path}/precis_figures');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static String _name(String path) => base64Url.encode(utf8.encode(path));
  static String? _path(String name) {
    try {
      return utf8.decode(base64Url.decode(name));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Set<String>> list() async {
    try {
      final d = await _dir();
      return {
        await for (final e in d.list())
          if (e is File) ?_path(e.uri.pathSegments.last),
      };
    } catch (_) {
      return {};
    }
  }

  // Recently shown pictures, so scrolling doesn't re-read the disk.
  final _recent = <String, Future<Uint8List?>>{};

  @override
  Future<Uint8List?> read(String path) {
    final hit = _recent.remove(path);
    if (hit != null) return _recent[path] = hit; // move to the end
    if (_recent.length >= 40) _recent.remove(_recent.keys.first);
    return _recent[path] = _readFile(path);
  }

  Future<Uint8List?> _readFile(String path) async {
    try {
      final f = File('${(await _dir()).path}/${_name(path)}');
      return await f.exists() ? await f.readAsBytes() : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String path, Uint8List bytes) async {
    final d = await _dir();
    final tmp = File('${d.path}/${_name(path)}.part');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename('${d.path}/${_name(path)}'); // never leave half a picture
  }

  @override
  Future<void> clear() async {
    _recent.clear();
    try {
      final d = await _dir();
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {}
  }
}

class MemoryFigureFileStore implements FigureFileStore {
  final files = <String, Uint8List>{};

  @override
  Future<Set<String>> list() async => files.keys.toSet();
  @override
  Future<Uint8List?> read(String path) async => files[path];
  @override
  Future<void> write(String path, Uint8List bytes) async => files[path] = bytes;
  @override
  Future<void> clear() async => files.clear();
}
