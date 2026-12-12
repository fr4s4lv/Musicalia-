import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:wakelock_plus/wakelock_plus.dart';

import '../servizi/biblioteca.dart';
import '../servizi/motore_onnx.dart';
import '../servizi/server_locale.dart';
import '../widget/pagina_web.dart';

/// Lettura di uno spartito PDF direttamente sul dispositivo (iPad, iPhone…):
/// la pagina web disegna il PDF e lo legge con homr in Pyodide.
/// Restituisce il brano aggiunto alla biblioteca, oppure null.
class LetturaPdfSchermata extends StatefulWidget {
  const LetturaPdfSchermata({super.key, required this.pdf, this.letture = 2, this.dpi = 240});
  final String pdf;
  final int letture;
  final int dpi;

  static Future<Brano?> apri(BuildContext context, String pdf, {int letture = 2, int dpi = 240}) =>
      Navigator.of(context).push<Brano>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => LetturaPdfSchermata(pdf: pdf, letture: letture, dpi: dpi)));

  @override
  State<LetturaPdfSchermata> createState() => _LetturaPdfSchermataState();
}

class _LetturaPdfSchermataState extends State<LetturaPdfSchermata> {
  String? _servito;
  bool _finito = false;
  bool _errore = false;
  String? _interrotta;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable().catchError((_) {});
    _prepara();
  }

  @override
  void dispose() {
    WakelockPlus.disable().catchError((_) {});
    MotoreOnnx.istanza.libera();
    super.dispose();
  }

  Future<void> _prepara() async {
    final cartella = await ServerLocale.cartellaLavoro();
    for (final f in cartella.listSync()) {
      try {
        f.deleteSync(recursive: true);
      } catch (_) {}
    }
    final nome = 'spartito-${DateTime.now().millisecondsSinceEpoch}.pdf';
    await File(widget.pdf).copy(p.join(cartella.path, nome));
    if (mounted) setState(() => _servito = '/lavoro/$nome');
  }

  /// Nomi di file senza senso (come quelli che iOS dà ai file condivisi da altre app).
  static bool _nomeAnonimo(String n) =>
      RegExp(r'^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$').hasMatch(n) ||
      RegExp(r'^(scan|scansione|img|image|document|documento)?[ _-]?\d*$', caseSensitive: false).hasMatch(n);

  Future<void> _fatto(String xml, [String titoloPdf = '', String autorePdf = '']) async {
    final cartella = await ServerLocale.cartellaLavoro();
    final nome = p.basenameWithoutExtension(widget.pdf).replaceAll(RegExp(r'[\\/:*?"<>|]'), '').trim();
    final f = File(p.join(cartella.path, '${nome.isEmpty ? 'Spartito' : nome}.musicxml'));
    await f.writeAsString(xml);
    final brano = await Biblioteca.istanza.importa(f.path, dettaglio: 'Riconosciuto da PDF', pdfOriginale: widget.pdf);
    // titolo e autore scritti dentro il PDF, se il nome del file non dice nulla
    final titolo = titoloPdf.trim();
    if (titolo.isNotEmpty && titolo.length < 120 && _nomeAnonimo(p.basenameWithoutExtension(widget.pdf))) {
      await Biblioteca.istanza.rinomina(brano, titolo, brano.autore.isEmpty ? autorePdf : brano.autore);
    }
    _finito = true;
    if (mounted) Navigator.of(context).pop(brano);
  }

  Future<bool> _confermaUscita() async {
    if (_finito || _errore) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Interrompere la lettura?'),
        content: const Text('Lo spartito non verrà aggiunto alla biblioteca.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Continuare')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Interrompere')),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final scuro = Theme.of(context).brightness == Brightness.dark;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (fatto, _) async {
        if (fatto) return;
        if (await _confermaUscita() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(p.basenameWithoutExtension(widget.pdf), overflow: TextOverflow.ellipsis),
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Interrompere',
            onPressed: () async {
              if (await _confermaUscita() && context.mounted) Navigator.of(context).pop();
            },
          ),
        ),
        body: _interrotta != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.memory, size: 48, color: Theme.of(context).colorScheme.error),
                    const SizedBox(height: 16),
                    Text('Lettura interrotta', style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 10),
                    Text(_interrotta!, textAlign: TextAlign.center),
                    const SizedBox(height: 20),
                    FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Chiudere')),
                  ]),
                ),
              )
            : _servito == null
            ? const Center(child: CircularProgressIndicator())
            : PaginaWeb(
                percorso: '/app/lettura-pdf.html',
                parametri: {
                  'pdf': _servito!,
                  'titolo': p.basenameWithoutExtension(widget.pdf),
                  'tema': scuro ? 'scuro' : 'chiaro',
                  if (Platform.isIOS) 'motore': 'nativo',
                  'dpi': '${widget.dpi}',
                  'letture': '${widget.letture}',
                },
                onTerminata: () {
                  _errore = true;
                  MotoreOnnx.istanza.libera();
                  if (mounted) {
                    setState(() => _interrotta = 'Il sistema ha chiuso il motore di lettura, quasi certamente per mancanza di memoria. '
                        'Chiudere le altre app aperte e riprovare; con spartiti di molte pagine può aiutare dividerli in PDF più brevi.');
                  }
                },
                onCreata: (c) {
                  c.addJavaScriptHandler(
                    handlerName: 'fatto',
                    callback: (a) {
                      if (a.isNotEmpty && a.first is String) {
                        _fatto(a.first as String, a.length > 1 ? '${a[1] ?? ''}' : '', a.length > 2 ? '${a[2] ?? ''}' : '');
                      }
                      return null;
                    },
                  );
                  c.addJavaScriptHandler(
                    handlerName: 'errore',
                    callback: (a) {
                      _errore = true;
                      return null;
                    },
                  );
                },
              ),
      ),
    );
  }
}
