import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'biblioteca.dart';

/// Avanzamento del riconoscimento: pagine fatte su pagine totali (0 se non ancora note).
class Avanzamento {
  const Avanzamento(this.fatte, this.totali, this.messaggio);
  final int fatte;
  final int totali;
  final String messaggio;
}

/// Lettura degli spartiti PDF con il programma di riconoscimento incluso nell'app
/// (homr con la correzione del ritmo). Disponibile su Mac e Windows.
class Riconoscimento {
  Riconoscimento._();
  static final Riconoscimento istanza = Riconoscimento._();

  Process? _processo;

  /// Vero mentre un riconoscimento è in corso (sul computer se ne fa uno alla volta).
  bool get occupato => _inCorso;
  bool _inCorso = false;
  bool _annullato = false;

  String? get percorsoProgramma {
    final eseguibile = File(Platform.resolvedExecutable);
    if (Platform.isWindows) {
      return p.join(eseguibile.parent.path, 'omr', 'musicalia-omr.exe');
    }
    if (Platform.isMacOS) {
      // Musicalia.app/Contents/MacOS/Musicalia -> Contents/Resources/omr/musicalia-omr
      return p.join(eseguibile.parent.parent.path, 'Resources', 'omr', 'musicalia-omr');
    }
    return null;
  }

  bool get disponibile {
    final pr = percorsoProgramma;
    return pr != null && File(pr).existsSync();
  }

  void annulla() {
    _annullato = true;
    _processo?.kill();
    _processo = null;
  }

  /// Riconosce il PDF e aggiunge il risultato alla biblioteca.
  Future<Brano> riconosci(String pdf, void Function(Avanzamento) avanzamento, {int letture = 2, int dpi = 300}) async {
    final r = await leggi(pdf, avanzamento, letture: letture, dpi: dpi);
    try {
      avanzamento(const Avanzamento(1, 1, 'Aggiunta alla biblioteca…'));
      return await Biblioteca.istanza.importa(r.path, dettaglio: 'Riconosciuto da PDF', pdfOriginale: pdf);
    } finally {
      try {
        await r.parent.delete(recursive: true);
      } catch (_) {}
    }
  }

  /// Riconosce il PDF e restituisce il file MusicXML prodotto, in una cartella
  /// temporanea che il chiamante deve cancellare.
  Future<File> leggi(String pdf, void Function(Avanzamento) avanzamento, {int letture = 2, int dpi = 300}) async {
    if (_inCorso) throw StateError('È già in corso la lettura di un altro spartito: riprovare tra poco.');
    _inCorso = true;
    try {
      return await _leggi(pdf, avanzamento, letture, dpi);
    } finally {
      _inCorso = false;
    }
  }

  Future<File> _leggi(String pdf, void Function(Avanzamento) avanzamento, int letture, int dpi) async {
    final programma = percorsoProgramma;
    if (programma == null || !File(programma).existsSync()) {
      throw StateError('Il riconoscimento dei PDF è disponibile su Mac e Windows.');
    }
    final tmp = await getTemporaryDirectory();
    final lavoro = await Directory(p.join(tmp.path, 'musicalia-pdf-${DateTime.now().millisecondsSinceEpoch}')).create(recursive: true);
    try {
      // copia locale: il programma lavora sempre su file accessibili all'app
      final nome = p.basenameWithoutExtension(pdf).replaceAll(RegExp(r'[\\/:*?"<>|]'), '');
      final entrata = p.join(lavoro.path, 'spartito${p.extension(pdf).toLowerCase()}');
      await File(pdf).copy(entrata);
      final uscita = p.join(lavoro.path, '$nome.musicxml');

      _annullato = false;
      avanzamento(const Avanzamento(0, 0, 'Preparazione…'));
      final proc = await Process.start(programma, [entrata, uscita, '$letture', '$dpi'], workingDirectory: lavoro.path);
      _processo = proc;
      var totali = 0, fatte = 0;
      String? esito;
      final errori = StringBuffer();
      final sub1 = proc.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((riga) {
        errori.writeln(riga);
        final m = RegExp(r'Merging (\d+) files').firstMatch(riga);
        if (m != null) totali = int.parse(m.group(1)!);
        if (riga.startsWith('Downloading')) avanzamento(Avanzamento(fatte, totali, 'Preparazione dei modelli…'));
        if (riga.startsWith('Rilettura della pagina')) {
          avanzamento(Avanzamento(fatte, totali, 'Pagina ${fatte + 1} di $totali: battute dubbie, nuova lettura'));
        } else if (riga.startsWith('Finished') || riga.startsWith('Skipping empty page')) {
          fatte++;
          avanzamento(Avanzamento(fatte, totali, 'Pagina $fatte di $totali'));
        } else if (totali > 0 && fatte == 0) {
          avanzamento(Avanzamento(0, totali, 'Lettura della pagina 1 di $totali'));
        }
      });
      final sub2 = proc.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((riga) {
        if (riga.startsWith('FATTO') || riga.startsWith('ERRORE')) esito = riga;
      });
      final codice = await proc.exitCode;
      await sub1.cancel();
      await sub2.cancel();
      _processo = null;
      if (_annullato) throw StateError('Lettura annullata.');
      if (codice != 0 || esito == null || !esito!.startsWith('FATTO') || !File(uscita).existsSync()) {
        final motivo = esito != null && esito!.startsWith('ERRORE') ? esito!.substring(7) : 'codice $codice';
        final coda = errori.toString().split('\n').where((r) => r.trim().isNotEmpty).toList();
        throw StateError('Riconoscimento non riuscito ($motivo).${coda.isNotEmpty ? '\n${coda.last}' : ''}');
      }
      return File(uscita);
    } catch (_) {
      try {
        await lavoro.delete(recursive: true);
      } catch (_) {}
      rethrow;
    }
  }
}
