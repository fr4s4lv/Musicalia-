import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

/// ONNX Runtime nativo per la lettura dei PDF su iPhone e iPad.
///
/// Il programma di lettura (Python, nella pagina web) manda qui ogni calcolo dei modelli
/// attraverso il server interno: così i modelli e la loro memoria stanno nell'app e non nel
/// motore web, che su iOS ha poca memoria a disposizione.
///
/// Richiesta e risposta: 4 byte (lunghezza dell'intestazione JSON), intestazione, dati.
/// Intestazione della richiesta: {modello, ingressi: [{nome, tipo, forma, inizio, lunghezza} | {nome, maniglia}], uscite}
/// Le uscite «cache_out…» del decodificatore restano qui (maniglia): tornano come ingressi al passo dopo.
class MotoreOnnx {
  MotoreOnnx._();
  static final MotoreOnnx istanza = MotoreOnnx._();

  final _ort = OnnxRuntime();
  final Map<String, OrtSession> _sessioni = {};
  final Map<int, OrtValue> _tenuti = {};
  int _prossima = 1;
  Future<void> _coda = Future.value();

  static String _gruppo(String nome) => nome.startsWith('segnet')
      ? 'segmentazione'
      : (nome.startsWith('encoder') || nome.startsWith('decoder'))
          ? 'trascrizione'
          : nome.startsWith('numbers')
              ? 'numeri'
              : 'piccoli';

  Future<OrtSession> _sessione(String nome) async {
    final g = _gruppo(nome);
    if (g != 'piccoli') {
      // un solo gruppo di modelli grandi alla volta
      for (final altro in _sessioni.keys.toList()) {
        final ga = _gruppo(altro);
        if (ga != g && ga != 'piccoli') {
          final s = _sessioni.remove(altro)!;
          try {
            await s.close();
          } catch (_) {}
        }
      }
    }
    return _sessioni[nome] ??= await _ort.createSessionFromAsset(
      'assets/web/omr/modelli/$nome',
      options: OrtSessionOptions(
        intraOpNumThreads: 4,
        useArena: false,
        useMemoryPattern: false,
        graphOptimizationLevel: OrtGraphOptimizationLevel.all,
        providers: [OrtProvider.CPU],
      ),
    );
  }

  /// Libera tutto (alla fine di una lettura).
  Future<void> libera() async {
    for (final v in _tenuti.values) {
      try {
        await v.dispose();
      } catch (_) {}
    }
    _tenuti.clear();
    for (final s in _sessioni.values) {
      try {
        await s.close();
      } catch (_) {}
    }
    _sessioni.clear();
  }

  /// Una richiesta alla volta, nell'ordine di arrivo.
  Future<Uint8List> esegui(Uint8List richiesta) {
    final r = _coda.then((_) => _esegui(richiesta));
    _coda = r.then((_) {}, onError: (_) {});
    return r;
  }

  Future<Uint8List> _esegui(Uint8List richiesta) async {
    final bd = ByteData.sublistView(richiesta);
    final lunghezza = bd.getUint32(0, Endian.little);
    final intest = jsonDecode(utf8.decode(richiesta.sublist(4, 4 + lunghezza))) as Map<String, dynamic>;
    final base = 4 + lunghezza;
    final modello = intest['modello'] as String;
    // Le memorie intermedie del decodificatore servono solo fra un passo e il successivo dello
    // stesso rigo: quando parte un altro modello (rigo nuovo, pagina nuova) quelle rimaste
    // dall'ultimo passo non servono più e vanno liberate, altrimenti si accumulano a ogni rigo.
    if (!modello.contains('decoder') && _tenuti.isNotEmpty) {
      for (final v in _tenuti.values) {
        try {
          await v.dispose();
        } catch (_) {}
      }
      _tenuti.clear();
    }
    final sessione = await _sessione(modello);

    final ingressi = <String, OrtValue>{};
    final daLiberare = <OrtValue>[];
    final consumati = <int>[];
    try {
      for (final i in (intest['ingressi'] as List).cast<Map<String, dynamic>>()) {
        final nome = i['nome'] as String;
        if (i['maniglia'] != null) {
          final m = (i['maniglia'] as num).toInt();
          final v = _tenuti[m];
          if (v == null) throw StateError('valore $m non più disponibile');
          ingressi[nome] = v;
          consumati.add(m);
          continue;
        }
        final forma = (i['forma'] as List).map((e) => (e as num).toInt()).toList();
        final inizio = base + (i['inizio'] as num).toInt();
        final byte = Uint8List.fromList(richiesta.sublist(inizio, inizio + (i['lunghezza'] as num).toInt()));
        final dati = switch (i['tipo'] as String) {
          'float32' => byte.buffer.asFloat32List(),
          'int64' => byte.buffer.asInt64List(),
          'int32' => byte.buffer.asInt32List(),
          'uint8' => byte,
          'bool' => byte.map((x) => x != 0).toList(),
          final t => throw UnsupportedError('tipo $t'),
        };
        final v = await OrtValue.fromList(dati, forma);
        ingressi[nome] = v;
        daLiberare.add(v);
      }

      final uscite = await sessione.run(ingressi);
      final nomi = (intest['uscite'] as List?)?.cast<String>() ?? sessione.outputNames;
      final descr = <Map<String, dynamic>>[];
      final blocchi = BytesBuilder(copy: false);
      var pos = 0;
      for (final e in uscite.entries) {
        if (!nomi.contains(e.key)) await e.value.dispose();
      }
      for (final nome in sessione.outputNames) {
        final v = uscite[nome];
        if (v == null || !nomi.contains(nome)) continue;
        final e = MapEntry(nome, v);
        final tipo = v.dataType.name;
        if (e.key.startsWith('cache_out')) {
          final m = _prossima++;
          _tenuti[m] = v;
          descr.add({'nome': e.key, 'tipo': tipo, 'forma': v.shape, 'maniglia': m});
          continue;
        }
        final dati = await v.asFlattenedList();
        final Uint8List b = switch (dati) {
          final TypedData t => t.buffer.asUint8List(t.offsetInBytes, t.lengthInBytes),
          final List l when tipo == 'bool' => Uint8List.fromList(l.map((x) => (x == true || x == 1) ? 1 : 0).toList()),
          final List l => Float32List.fromList(l.map((x) => (x as num).toDouble()).toList()).buffer.asUint8List(),
          _ => Uint8List(0),
        };
        await v.dispose();
        descr.add({'nome': e.key, 'tipo': tipo == 'bool' ? 'bool' : tipo, 'forma': v.shape, 'inizio': pos, 'lunghezza': b.length});
        blocchi.add(b);
        pos += b.length;
      }
      final testa = utf8.encode(jsonEncode({'uscite': descr}));
      final out = BytesBuilder(copy: false)
        ..add((ByteData(4)..setUint32(0, testa.length, Endian.little)).buffer.asUint8List())
        ..add(testa)
        ..add(blocchi.takeBytes());
      return out.takeBytes();
    } finally {
      for (final v in daLiberare) {
        try {
          await v.dispose();
        } catch (_) {}
      }
      for (final m in consumati) {
        final v = _tenuti.remove(m);
        if (v != null) {
          try {
            await v.dispose();
          } catch (_) {}
        }
      }
    }
  }
}
