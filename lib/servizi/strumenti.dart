import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class Classe {
  const Classe(this.id, this.nome, this.sottotitolo);
  final String id;
  final String nome;
  final String sottotitolo;
}

class Strumento {
  const Strumento({
    required this.id,
    required this.nome,
    required this.classe,
    required this.famiglia,
    required this.suono,
    required this.min,
    required this.max,
    this.provvisorio = false,
  });
  final String id;
  final String nome;
  final String classe;
  final String famiglia;
  final String suono;
  final int min;
  final int max;
  final bool provvisorio;

  String get iniziale => nome.substring(0, 1);
}

class Catalogo {
  Catalogo._();
  static final Catalogo istanza = Catalogo._();

  List<Classe> classi = [];
  List<Strumento> strumenti = [];

  Future<void> carica() async {
    if (strumenti.isNotEmpty) return;
    final j = jsonDecode(await rootBundle.loadString('assets/dati/strumenti.json')) as Map<String, dynamic>;
    classi = (j['classi'] as List)
        .map((c) => Classe(c['id'] as String, c['nome'] as String, c['sottotitolo'] as String))
        .toList();
    strumenti = (j['strumenti'] as List)
        .map((s) => Strumento(
              id: s['id'] as String,
              nome: s['nome'] as String,
              classe: s['classe'] as String,
              famiglia: s['famiglia'] as String,
              suono: s['suono'] as String,
              min: s['min'] as int,
              max: s['max'] as int,
              provvisorio: s['provvisorio'] as bool? ?? false,
            ))
        .toList();
  }

  Strumento? perId(String id) {
    for (final s in strumenti) {
      if (s.id == id) return s;
    }
    return null;
  }

  Classe? classe(String id) {
    for (final c in classi) {
      if (c.id == id) return c;
    }
    return null;
  }
}

const _nomiNote = ['Do', 'Do♯', 'Re', 'Mi♭', 'Mi', 'Fa', 'Fa♯', 'Sol', 'La♭', 'La', 'Si♭', 'Si'];
String nomeNota(int m) => '${_nomiNote[m % 12]}${m ~/ 12 - 1}';

/// Tema chiaro/scuro, salvato tra una sessione e l'altra.
class Impostazioni {
  Impostazioni._();
  static final Impostazioni istanza = Impostazioni._();

  final tema = ValueNotifier<ThemeMode>(ThemeMode.system);

  /// Letture di ogni pagina dubbia nel riconoscimento dei PDF: 1 normale, 2 accurata, 3 massima.
  final letture = ValueNotifier<int>(2);

  /// Risoluzione con cui si leggono le pagine dei PDF (punti per pollice).
  final risoluzione = ValueNotifier<int>(Platform.isIOS ? 240 : 300);

  /// Chiedere modalità e risoluzione a ogni importazione di un PDF.
  final chiediAllaLettura = ValueNotifier<bool>(true);

  Future<File> get _file async {
    final d = await getApplicationSupportDirectory();
    final c = Directory(p.join(d.path, 'Musicalia'));
    if (!await c.exists()) await c.create(recursive: true);
    return File(p.join(c.path, 'impostazioni.json'));
  }

  Future<void> carica() async {
    try {
      final f = await _file;
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        tema.value = ThemeMode.values.firstWhere((m) => m.name == j['tema'], orElse: () => ThemeMode.system);
        final l = j['letture'];
        if (l is int && l >= 1 && l <= 3) letture.value = l;
        final r = j['risoluzione'];
        if (r is int && r >= 150 && r <= 450) risoluzione.value = r;
        if (j['chiedi'] is bool) chiediAllaLettura.value = j['chiedi'] as bool;
      }
    } catch (_) {}
  }

  Future<void> impostaTema(ThemeMode m) async {
    tema.value = m;
    await _salva();
  }

  Future<void> impostaLetture(int n) async {
    letture.value = n.clamp(1, 3);
    await _salva();
  }

  Future<void> impostaRisoluzione(int dpi) async {
    risoluzione.value = dpi.clamp(150, 450);
    await _salva();
  }

  Future<void> impostaChiedi(bool si) async {
    chiediAllaLettura.value = si;
    await _salva();
  }

  Future<void> _salva() async {
    try {
      await (await _file).writeAsString(jsonEncode({'tema': tema.value.name, 'letture': letture.value, 'risoluzione': risoluzione.value, 'chiedi': chiediAllaLettura.value}));
    } catch (_) {}
  }
}
