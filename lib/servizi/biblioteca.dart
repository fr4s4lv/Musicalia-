import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'composizioni.dart';

class Brano {
  Brano({
    required this.file,
    required this.titolo,
    this.autore = '',
    this.dettaglio = '',
    this.strumento = 'pianoforte',
    this.importato = false,
    this.originale,
    this.correzione,
    DateTime? aggiunto,
    DateTime? modificato,
  })  : aggiunto = aggiunto ?? DateTime.now(),
        modificato = modificato ?? aggiunto ?? DateTime.now();

  final String file;
  String titolo;
  String autore;
  String dettaglio;
  String strumento;
  final bool importato;

  /// PDF da cui il brano è stato riconosciuto (nella stessa cartella), se c'è.
  String? originale;

  /// Composizione di Scrittura con cui lo spartito è stato corretto (si riapre quella).
  String? correzione;
  final DateTime aggiunto;

  /// Ultima modifica di titolo, autore o strumento (per la sincronizzazione).
  DateTime modificato;

  /// Indirizzo del file sul server locale.
  /// Indirizzo del PDF originale sul server locale.
  String? get originaleServer => originale == null ? null : '/brani/importati/${Uri.encodeComponent(originale!)}';

  /// Si può aprire nell'editor per correggerlo (MusicXML, compresso o no).
  bool get correggibile => ['.musicxml', '.xml', '.mxl'].contains(p.extension(file).toLowerCase());

  String get percorsoServer => importato ? '/brani/importati/${Uri.encodeComponent(file)}' : '/brani/${Uri.encodeComponent(file)}';

  factory Brano.daJson(Map<String, dynamic> j, {bool importato = false}) => Brano(
        file: j['file'] as String,
        titolo: j['titolo'] as String? ?? '',
        autore: j['autore'] as String? ?? '',
        dettaglio: j['dettaglio'] as String? ?? '',
        strumento: j['strumento'] as String? ?? 'pianoforte',
        importato: importato,
        originale: j['originale'] as String?,
        correzione: j['correzione'] as String?,
        aggiunto: DateTime.tryParse(j['aggiunto'] as String? ?? ''),
        modificato: DateTime.tryParse(j['modificato'] as String? ?? ''),
      );

  Map<String, dynamic> aJson() => {
        'file': file,
        'titolo': titolo,
        'autore': autore,
        'dettaglio': dettaglio,
        'strumento': strumento,
        if (originale != null) 'originale': originale,
        if (correzione != null) 'correzione': correzione,
        'modificato': modificato.toUtc().toIso8601String(),
        'aggiunto': aggiunto.toIso8601String(),
      };
}

/// Elenco dei brani: quelli inclusi nell'app e quelli importati.
class Biblioteca extends ChangeNotifier {
  Biblioteca._();
  static final Biblioteca istanza = Biblioteca._();

  final List<Brano> inclusi = [];
  final List<Brano> importati = [];
  final Map<String, String> _strumentiScelti = {};
  bool caricata = false;

  static const estensioni = ['.musicxml', '.xml', '.mxl', '.mei', '.krn'];

  Future<Directory> _cartellaDati() async {
    final doc = await getApplicationSupportDirectory();
    final d = Directory(p.join(doc.path, 'Musicalia'));
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  Directory? _importati;

  /// Spartiti riconosciuti o importati, con i PDF originali. Su iPhone e iPad stanno
  /// nella cartella dell'app visibile in File («Sul mio iPad › Musicalia › Spartiti»).
  Future<Directory> cartellaImportati() async {
    if (_importati != null) return _importati!;
    final interna = Directory(p.join((await _cartellaDati()).path, 'brani'));
    Directory d = interna;
    if (Platform.isIOS) {
      d = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'Spartiti'));
      if (!await d.exists()) await d.create(recursive: true);
      // spostamento, una volta, dalla cartella interna usata dalle versioni precedenti
      if (await interna.exists()) {
        await for (final f in interna.list()) {
          if (f is File) {
            final dest = p.join(d.path, p.basename(f.path));
            if (!await File(dest).exists()) {
              try {
                await f.rename(dest);
              } catch (_) {
                await f.copy(dest);
                await f.delete();
              }
            }
          }
        }
        try {
          await interna.delete(recursive: true);
        } catch (_) {}
      }
    }
    if (!await d.exists()) await d.create(recursive: true);
    return _importati = d;
  }

  Future<File> get _fileIndice async => File(p.join((await _cartellaDati()).path, 'biblioteca.json'));

  Future<void> carica() async {
    if (caricata) return;
    final testo = await rootBundle.loadString('assets/brani/indice.json');
    inclusi
      ..clear()
      ..addAll((jsonDecode(testo) as List).map((e) => Brano.daJson(e as Map<String, dynamic>)));
    try {
      final f = await _fileIndice;
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        importati
          ..clear()
          ..addAll((j['importati'] as List? ?? []).map((e) => Brano.daJson(e as Map<String, dynamic>, importato: true)));
        _strumentiScelti
          ..clear()
          ..addAll((j['strumenti'] as Map? ?? {}).map((k, v) => MapEntry(k as String, v as String)));
      }
    } catch (_) {/* indice danneggiato: si riparte vuoti */}
    for (final b in inclusi) {
      b.strumento = _strumentiScelti[b.file] ?? b.strumento;
    }
    caricata = true;
    notifyListeners();
  }

  Future<void> _salva() async {
    final f = await _fileIndice;
    await f.writeAsString(jsonEncode({
      'importati': importati.map((b) => b.aJson()).toList(),
      'strumenti': _strumentiScelti,
    }));
  }

  Future<void> impostaStrumento(Brano b, String strumento) async {
    b.strumento = strumento;
    b.modificato = DateTime.now();
    _strumentiScelti[b.file] = strumento;
    await _salva();
    notifyListeners();
  }

  /// Scrive nello spartito la versione corretta in Scrittura. La prima volta
  /// conserva la lettura originale, che si può ripristinare.
  Future<void> salvaCorrezione(Brano b, String xml, String idComposizione) async {
    final est = p.extension(b.file).toLowerCase();
    b.correzione = idComposizione;
    if (est == '.musicxml' || est == '.xml') {
      final f = File(p.join((await cartellaImportati()).path, b.file));
      final copia = await _copiaLettura(b);
      if (!await copia.exists() && await f.exists()) await f.copy(copia.path);
      await f.writeAsString(xml);
    }
    b.modificato = DateTime.now();
    await _salva();
    notifyListeners();
  }

  Future<File> _copiaLettura(Brano b) async {
    final d = Directory(p.join((await _cartellaDati()).path, 'letture originali'));
    if (!await d.exists()) await d.create(recursive: true);
    return File(p.join(d.path, b.file));
  }

  Future<bool> haLetturaOriginale(Brano b) async => (await _copiaLettura(b)).exists();

  /// Torna allo spartito come era uscito dal riconoscimento.
  Future<void> ripristinaLettura(Brano b) async {
    final copia = await _copiaLettura(b);
    if (!await copia.exists()) return;
    await copia.copy(p.join((await cartellaImportati()).path, b.file));
    await copia.delete();
    if (b.correzione != null) await Composizioni.istanza.elimina(b.correzione!);
    b.correzione = null;
    b.modificato = DateTime.now();
    await _salva();
    notifyListeners();
  }

  /// Cambia titolo e autore di uno spartito importato.
  Future<void> rinomina(Brano b, String titolo, String autore) async {
    if (titolo.trim().isNotEmpty) b.titolo = titolo.trim();
    b.autore = autore.trim();
    b.modificato = DateTime.now();
    await _salva();
    notifyListeners();
  }

  /// Copia il file nella biblioteca e ne legge titolo e autore.
  Future<Brano> importa(String percorso, {String dettaglio = 'Importato', String? pdfOriginale}) async {
    final orig = File(percorso);
    final est = p.extension(percorso).toLowerCase();
    if (!estensioni.contains(est)) {
      throw const FormatException('formato');
    }
    final bytes = await orig.readAsBytes();
    final cartella = await cartellaImportati();
    final base = p.basenameWithoutExtension(percorso).replaceAll(RegExp(r'[\\/:*?"<>|]'), '').trim();
    var nome = '${base.isEmpty ? 'Spartito' : base} ${_sigla()}$est';
    while (await File(p.join(cartella.path, nome)).exists()) {
      nome = '${base.isEmpty ? 'Spartito' : base} ${_sigla()}$est';
    }
    await File(p.join(cartella.path, nome)).writeAsBytes(bytes);
    final meta = _leggiMetadati(bytes, est);
    final b = Brano(
      file: nome,
      titolo: meta.titolo ?? p.basenameWithoutExtension(percorso),
      autore: meta.autore ?? '',
      dettaglio: dettaglio,
      importato: true,
    );
    if (pdfOriginale != null) {
      try {
        final nomePdf = '${p.basenameWithoutExtension(nome)}.pdf';
        await File(pdfOriginale).copy(p.join(cartella.path, nomePdf));
        b.originale = nomePdf;
      } catch (_) {/* senza originale si può comunque correggere */}
    }
    importati.insert(0, b);
    await _salva();
    notifyListeners();
    return b;
  }

  /// Aggiunge un brano scritto nella sezione Scrittura (MEI).
  Future<Brano> aggiungiTesto(String nome, String testo,
      {required String titolo, String autore = '', String strumento = 'pianoforte', String dettaglio = 'Dalla Scrittura'}) async {
    final cartella = await cartellaImportati();
    final est = p.extension(nome).isEmpty ? '.mei' : p.extension(nome).toLowerCase();
    final base = p.basenameWithoutExtension(nome).replaceAll(RegExp(r'[\\/:*?"<>|]'), '');
    var file = '$base ${_sigla()}$est';
    while (await File(p.join(cartella.path, file)).exists()) {
      file = '$base ${_sigla()}$est';
    }
    await File(p.join(cartella.path, file)).writeAsString(testo);
    final b = Brano(file: file, titolo: titolo, autore: autore, dettaglio: dettaglio, strumento: strumento, importato: true);
    importati.insert(0, b);
    await _salva();
    notifyListeners();
    return b;
  }

  /// Sigla breve e casuale che rende unici i nomi dei file fra i dispositivi.
  String _sigla() {
    const c = 'abcdefghijkmnpqrstuvwxyz23456789';
    final r = Random();
    return List.generate(5, (_) => c[r.nextInt(c.length)]).join();
  }

  // ---- sincronizzazione

  /// Metadati di uno spartito importato, come vengono scritti nella cartella condivisa.
  Map<String, dynamic> metadati(Brano b) => b.aJson();

  /// Aggiunge o aggiorna uno spartito arrivato dalla cartella condivisa (i file sono già al loro posto).
  Future<void> daSincronia(Map<String, dynamic> j) async {
    final nuovo = Brano.daJson(j, importato: true);
    final i = importati.indexWhere((b) => b.file == nuovo.file);
    if (i >= 0) {
      importati[i] = nuovo;
    } else {
      importati.insert(0, nuovo);
      importati.sort((a, b) => b.aggiunto.compareTo(a.aggiunto));
    }
    await _salva();
    notifyListeners();
  }

  /// Toglie uno spartito eliminato su un altro dispositivo.
  Future<void> eliminatoAltrove(String file) async {
    final i = importati.indexWhere((b) => b.file == file);
    if (i >= 0) await elimina(importati[i]);
  }

  Future<void> elimina(Brano b) async {
    if (!b.importato) return;
    importati.remove(b);
    final f = File(p.join((await cartellaImportati()).path, b.file));
    if (await f.exists()) await f.delete();
    if (b.originale != null) {
      final o = File(p.join((await cartellaImportati()).path, b.originale!));
      if (await o.exists()) await o.delete();
    }
    await _salva();
    notifyListeners();
  }

  ({String? titolo, String? autore}) _leggiMetadati(List<int> bytes, String est) {
    try {
      String xml;
      if (est == '.mxl') {
        final arch = ZipDecoder().decodeBytes(bytes);
        String? radice;
        final container = arch.findFile('META-INF/container.xml');
        if (container != null) {
          final c = utf8.decode(container.content as List<int>, allowMalformed: true);
          radice = RegExp(r'full-path="([^"]+)"').firstMatch(c)?.group(1);
        }
        final f = radice != null
            ? arch.findFile(radice)
            : arch.files.firstWhere((f) => f.name.endsWith('.xml') && !f.name.startsWith('META-INF'));
        xml = utf8.decode(f!.content as List<int>, allowMalformed: true);
      } else {
        xml = utf8.decode(bytes, allowMalformed: true);
      }
      String? cerca(String re) {
        final m = RegExp(re, dotAll: !re.startsWith('^'), multiLine: true).firstMatch(xml);
        final v = m?.group(1)?.trim();
        return (v == null || v.isEmpty) ? null : _sistema(v);
      }

      return (
        titolo: cerca(r'^!!!OTL[^:\n]*:[ \t]*(.+)$') ?? cerca(r'<work-title>(.*?)</work-title>') ?? cerca(r'<movement-title>(.*?)</movement-title>') ?? cerca(r'<title[^>]*>([^<]+)</title>'),
        autore: cerca(r'<creator type="composer">(.*?)</creator>') ?? cerca(r'<persName role="composer">(.*?)</persName>') ?? cerca(r'^!!!COM[^:\n]*:[ \t]*(.+)$'),
      );
    } catch (_) {
      return (titolo: null, autore: null);
    }
  }

  String _sistema(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&apos;', "'")
      .replaceAll('&quot;', '"')
      .replaceAll(RegExp(r'\s+'), ' ');
}
