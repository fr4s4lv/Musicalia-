import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../main.dart' show PulsanteTema;
import '../servizi/biblioteca.dart';
import '../servizi/composizioni.dart';
import '../servizi/salvataggio.dart';
import '../widget/pagina_web.dart';
import '../tema.dart';
import '../widget/ornamenti.dart';

class ScritturaSchermata extends StatefulWidget {
  const ScritturaSchermata({super.key});

  @override
  State<ScritturaSchermata> createState() => _ScritturaSchermataState();
}

class _ScritturaSchermataState extends State<ScritturaSchermata> {
  @override
  void initState() {
    super.initState();
    Composizioni.istanza.carica();
  }

  void _apri(String id, {bool nuova = false}) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditorSchermata(id: id, nuova: nuova))).then((_) => Composizioni.istanza.carica());
  }

  Future<void> _importa() async {
    final messaggi = ScaffoldMessenger.of(context);
    final r = await FilePicker.platform.pickFiles(type: FileType.any);
    final percorso = r?.files.single.path;
    if (percorso == null) return;
    try {
      final id = await Composizioni.istanza.importa(percorso);
      _apri(id);
    } catch (_) {
      messaggi.showSnackBar(const SnackBar(content: Text('Il file non è una composizione di Musicalia.')));
    }
  }

  Future<void> _menu(Composizione c) async {
    final scelta = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Apri'), onTap: () => Navigator.pop(ctx, 'apri')),
          ListTile(leading: const Icon(Icons.copy_outlined), title: const Text('Duplica'), onTap: () => Navigator.pop(ctx, 'duplica')),
          ListTile(leading: const Icon(Icons.delete_outline), title: const Text('Elimina'), onTap: () => Navigator.pop(ctx, 'elimina')),
        ]),
      ),
    );
    if (!mounted) return;
    if (scelta == 'apri') _apri(c.id);
    if (scelta == 'duplica') await Composizioni.istanza.duplica(c.id);
    if (scelta == 'elimina') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('Eliminare «${c.titolo}»?'),
          content: const Text('La composizione verrà cancellata definitivamente.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annulla')),
            TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Elimina')),
          ],
        ),
      );
      if (ok == true) await Composizioni.istanza.elimina(c.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final schema = Theme.of(context).colorScheme;
    final largo = MediaQuery.sizeOf(context).width >= 820;
    final scuro = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _apri(Composizioni.istanza.nuovoId(), nuova: true),
        icon: const Icon(Icons.add),
        label: const Text('Nuova composizione', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      body: ListenableBuilder(
        listenable: Composizioni.istanza,
        builder: (context, _) {
          final elenco = Composizioni.istanza.elenco;
          return CustomScrollView(slivers: [
            SliverSafeArea(
              bottom: false,
              sliver: SliverPadding(
                padding: const EdgeInsets.fromLTRB(28, 28, 20, 4),
                sliver: SliverToBoxAdapter(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('COMPORRE', style: t.labelSmall?.copyWith(color: schema.primary, letterSpacing: 4)),
                        const SizedBox(height: 6),
                        Text('Scrittura', style: t.displayLarge?.copyWith(fontSize: largo ? 64 : 48)),
                        const SizedBox(height: 4),
                        Text('Pentagramma, note e segni: scrivere, ascoltare, esportare',
                            style: t.titleLarge?.copyWith(fontStyle: FontStyle.italic, fontWeight: FontWeight.w400, color: schema.onSurfaceVariant, fontSize: 21)),
                      ]),
                    ),
                    if (!largo) const PulsanteTema(),
                    IconButton(tooltip: 'Importa un file .musicalia', icon: const Icon(Icons.file_open_outlined), onPressed: _importa),
                  ]),
                ),
              ),
            ),
            const SliverPadding(padding: EdgeInsets.symmetric(horizontal: 24), sliver: SliverToBoxAdapter(child: TitoloSezione('Le mie composizioni'))),
            if (elenco.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                sliver: SliverToBoxAdapter(
                  child: Container(
                    padding: const EdgeInsets.all(26),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: schema.primary.withValues(alpha: 0.4)),
                      color: schema.surface.withValues(alpha: 0.5),
                    ),
                    child: Row(children: [
                      Image.asset('assets/img/chiave.png', height: 58, color: schema.primary),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Il foglio è bianco', style: t.titleLarge),
                          const SizedBox(height: 4),
                          Text('Toccare «Nuova composizione» per scegliere organico, tonalità e tempo e iniziare a scrivere.',
                              style: t.bodyMedium?.copyWith(color: schema.onSurfaceVariant)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 330, mainAxisSpacing: 20, crossAxisSpacing: 20, mainAxisExtent: 214),
                  delegate: SliverChildBuilderDelegate((context, i) {
                    final c = elenco[i];
                    final d = c.modificata;
                    return Material(
                      color: scuro ? Colori.noceCarta : Colori.carta,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _apri(c.id),
                        onLongPress: () => _menu(c),
                        onSecondaryTap: () => _menu(c),
                        child: Container(
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: schema.outline)),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Container(
                              height: 92,
                              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                              child: PentagrammaDecorativo(seme: c.id, colore: scuro ? Colori.avorioTesto : Colori.inchiostro),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(18, 2, 8, 12),
                                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(c.titolo, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.titleLarge),
                                      Text(c.autore.isEmpty ? 'Autore non indicato' : c.autore, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                                      const Spacer(),
                                      Text('Modificata il ${d.day}/${d.month}/${d.year}', style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
                                    ]),
                                  ),
                                  IconButton(icon: const Icon(Icons.more_vert), onPressed: () => _menu(c)),
                                ]),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    );
                  }, childCount: elenco.length),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 110)),
          ]);
        },
      ),
    );
  }
}

class EditorSchermata extends StatefulWidget {
  const EditorSchermata({super.key, required this.id, this.nuova = false, this.da, this.originale, this.brano});
  final String id;
  final bool nuova;

  /// Brano (MusicXML) da importare per correggerlo, con l'eventuale PDF originale.
  final String? da;
  final String? originale;

  /// Spartito della biblioteca che si sta correggendo: le modifiche vi vengono scritte.
  final Brano? brano;

  @override
  State<EditorSchermata> createState() => _EditorSchermataState();
}

class _EditorSchermataState extends State<EditorSchermata> {
  InAppWebViewController? _c;
  bool _salvato = false;

  /// Prima di uscire si salva subito (il salvataggio automatico aspetta un attimo dopo ogni modifica).
  Future<void> _salvaOra() async {
    try {
      await _c?.evaluateJavascript(source: 'window.salvaOra && window.salvaOra()').timeout(const Duration(seconds: 3));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final scuro = Theme.of(context).brightness == Brightness.dark;
    final messaggi = ScaffoldMessenger.of(context);
    final brano = widget.brano;
    return PopScope(
      canPop: _salvato,
      onPopInvokedWithResult: (fatto, _) async {
        if (fatto) return;
        await _salvaOra();
        if (!mounted) return;
        setState(() => _salvato = true);
        Navigator.of(this.context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 44,
          title: Text(brano != null ? 'Correzione: ${brano.titolo}' : 'Scrittura', style: const TextStyle(fontSize: 20)),
        ),
        body: PaginaWeb(
          key: ValueKey(scuro),
          percorso: '/app/scrittura.html',
          parametri: {
            'id': widget.id,
            if (widget.nuova) 'nuovo': '1',
            if (widget.da != null) 'da': widget.da!,
            if (widget.originale != null) 'originale': widget.originale!,
            if (brano != null) 'brano': '1',
            'tema': scuro ? 'scuro' : 'chiaro',
          },
          onCreata: (c) {
            _c = c;
            c.addJavaScriptHandler(
              handlerName: 'salva',
              callback: (a) async {
                if (a.length >= 2) await Composizioni.istanza.salva(a[0] as String, a[1] as String);
                return true;
              },
            );
            c.addJavaScriptHandler(
              handlerName: 'salvaBrano',
              callback: (a) async {
                if (brano != null && a.isNotEmpty) await Biblioteca.istanza.salvaCorrezione(brano, a[0] as String, widget.id);
                return true;
              },
            );
            c.addJavaScriptHandler(
              handlerName: 'esporta',
              callback: (a) async {
                try {
                  return await salvaFileConNome(a[0] as String, a[1] as String);
                } catch (_) {
                  messaggi.showSnackBar(const SnackBar(content: Text('Non è stato possibile salvare il file.')));
                  return false;
                }
              },
            );
            c.addJavaScriptHandler(
              handlerName: 'biblioteca',
              callback: (a) async {
                await Biblioteca.istanza.aggiungiTesto(a[0] as String, a[1] as String,
                    titolo: a[2] as String, autore: a[3] as String, strumento: a[4] as String);
                return true;
              },
            );
          },
        ),
      ),
    );
  }
}
