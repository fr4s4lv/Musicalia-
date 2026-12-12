import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../main.dart' show PulsanteTema;
import '../servizi/biblioteca.dart';
import '../servizi/salvataggio.dart';
import '../widget/scelta_lettura.dart';
import '../servizi/riconoscimento.dart';
import '../servizi/strumenti.dart';
import '../tema.dart';
import '../widget/ornamenti.dart';
import 'archivio_schermata.dart';
import '../servizi/composizioni.dart';
import 'scrittura_schermata.dart';
import 'leggio_schermata.dart';
import 'lettura_pdf_schermata.dart';
import 'impostazioni_schermata.dart';

class BibliotecaSchermata extends StatelessWidget {
  const BibliotecaSchermata({super.key});

  Future<void> _importa(BuildContext context) async {
    final messaggi = ScaffoldMessenger.of(context);
    final r = await FilePicker.platform.pickFiles(type: FileType.any, allowMultiple: true);
    if (r == null) return;
    final percorsi = <String>[];
    for (final f in r.files) {
      if (f.path == null) {
        messaggi.showSnackBar(SnackBar(content: Text('Non è stato possibile aprire «${f.name}».')));
      } else {
        percorsi.add(f.path!);
      }
    }
    if (context.mounted) await apriPercorsi(context, percorsi);
  }

  /// Apre file arrivati dal selettore o dal sistema («Apri con Musicalia»):
  /// i PDF vengono letti, gli spartiti aggiunti alla biblioteca, le composizioni aperte in Scrittura.
  Future<void> apriPercorsi(BuildContext context, List<String> percorsi) async {
    final messaggi = ScaffoldMessenger.of(context);
    var importati = 0;
    Brano? ultimo;
    final pdfs = <String>[];
    for (final percorso in percorsi) {
      final est = p.extension(percorso).toLowerCase();
      if (est == '.musicalia') {
        try {
          final id = await Composizioni.istanza.importa(percorso);
          if (context.mounted) {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditorSchermata(id: id)));
            Composizioni.istanza.carica();
          }
        } catch (_) {
          messaggi.showSnackBar(SnackBar(content: Text('«${p.basename(percorso)}» non è una composizione di Musicalia.')));
        }
        continue;
      }
      if (est == '.pdf') {
        pdfs.add(percorso);
        continue;
      }
      try {
        ultimo = await Biblioteca.istanza.importa(percorso);
        importati++;
      } catch (_) {
        messaggi.showSnackBar(SnackBar(content: Text('«${p.basename(percorso)}» non è un file MusicXML.')));
      }
    }
    final scelta = pdfs.isNotEmpty && context.mounted ? await SceltaLettura.chiedi(context, pdf: pdfs.length) : null;
    if (scelta != null && context.mounted) {
      if (!Riconoscimento.istanza.disponibile) {
        // iPad e iPhone: la lettura avviene sul dispositivo
        for (final pdf in pdfs) {
          if (!context.mounted) break;
          final brano = await LetturaPdfSchermata.apri(context, pdf, letture: scelta.letture, dpi: scelta.dpi);
          if (brano != null && context.mounted) _apri(context, brano);
        }
      } else {
        for (final pdf in pdfs) {
          if (!context.mounted) break;
          final brano = await _riconosci(context, pdf, scelta);
          if (brano != null && context.mounted) _apri(context, brano);
        }
      }
    }
    if (importati == 1 && percorsi.length == 1 && ultimo != null && context.mounted) {
      _apri(context, ultimo);
    } else if (importati > 0) {
      messaggi.showSnackBar(SnackBar(content: Text(importati == 1 ? 'Spartito aggiunto alla biblioteca.' : '$importati spartiti aggiunti alla biblioteca.')));
    }
  }

  Future<Brano?> _riconosci(BuildContext context, String pdf, SceltaLettura scelta) async {
    final stato = ValueNotifier(const Avanzamento(0, 0, 'Avvio…'));
    Brano? risultato;
    Object? errore;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: Text('Lettura di «${p.basenameWithoutExtension(pdf)}»'),
        content: ValueListenableBuilder<Avanzamento>(
          valueListenable: stato,
          builder: (_, a, __) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            LinearProgressIndicator(value: a.totali > 0 ? a.fatte / a.totali : null),
            const SizedBox(height: 12),
            Text(a.messaggio),
            const SizedBox(height: 6),
            Text('Il riconoscimento richiede da qualche secondo a mezzo minuto per pagina.', style: Theme.of(c).textTheme.bodySmall),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Riconoscimento.istanza.annulla();
            },
            child: const Text('Annulla'),
          ),
        ],
      ),
    );
    try {
      risultato = await Riconoscimento.istanza.riconosci(pdf, (a) => stato.value = a, letture: scelta.letture, dpi: scelta.dpi);
    } catch (e) {
      errore = e;
    }
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    if (errore != null && context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Lettura non riuscita'),
          content: Text('$errore'.replaceFirst('Bad state: ', '')),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Chiudi'))],
        ),
      );
    }
    return risultato;
  }

  void _apri(BuildContext context, Brano b) {
    Navigator.of(context).push(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 420),
      pageBuilder: (_, __, ___) => LeggioSchermata(brano: b),
      transitionsBuilder: (_, a, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final schema = Theme.of(context).colorScheme;
    final largo = MediaQuery.sizeOf(context).width >= 820;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _importa(context),
        icon: const Icon(Icons.add),
        label: const Text('Importa spartito', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      body: ListenableBuilder(
        listenable: Biblioteca.istanza,
        builder: (context, _) {
          final bib = Biblioteca.istanza;
          return CustomScrollView(
            slivers: [
              SliverSafeArea(
                bottom: false,
                sliver: SliverPadding(
                  padding: const EdgeInsets.fromLTRB(28, 28, 20, 4),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('MUSICALIA', style: t.labelSmall?.copyWith(color: schema.primary, letterSpacing: 4)),
                              const SizedBox(height: 6),
                              Text('Biblioteca', style: t.displayLarge?.copyWith(fontSize: largo ? 64 : 48)),
                              const SizedBox(height: 4),
                              Text('Gli spartiti da leggere, ascoltare e studiare',
                                  style: t.titleLarge?.copyWith(fontStyle: FontStyle.italic, fontWeight: FontWeight.w400, color: schema.onSurfaceVariant, fontSize: 21)),
                              const SizedBox(height: 16),
                              FilledButton.tonalIcon(
                                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ArchivioSchermata())),
                                icon: const Icon(Icons.travel_explore),
                                label: const Text('Cercare nell\'archivio di spartiti'),
                              ),
                            ],
                          ),
                        ),
                        if (!largo) const PulsanteTema(),
                        IconButton(tooltip: 'Impostazioni', icon: const Icon(Icons.settings_outlined), onPressed: () => ImpostazioniSchermata.apri(context)),
                      ],
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                sliver: SliverToBoxAdapter(child: TitoloSezione('I miei spartiti', sottotitolo: bib.importati.isEmpty ? null : '${bib.importati.length}')),
              ),
              if (bib.importati.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  sliver: SliverToBoxAdapter(child: _Vuoto(onImporta: () => _importa(context))),
                )
              else
                _griglia(context, bib.importati),
              const SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                sliver: SliverToBoxAdapter(child: TitoloSezione('Brani di esempio', sottotitolo: 'pubblico dominio')),
              ),
              _griglia(context, bib.inclusi),
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          );
        },
      ),
    );
  }

  Widget _griglia(BuildContext context, List<Brano> brani) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 330,
          mainAxisSpacing: 20,
          crossAxisSpacing: 20,
          mainAxisExtent: 238,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, i) => _SchedaBrano(brano: brani[i], onApri: () => _apri(context, brani[i])),
          childCount: brani.length,
        ),
      ),
    );
  }
}

class _SchedaBrano extends StatefulWidget {
  const _SchedaBrano({required this.brano, required this.onApri});
  final Brano brano;
  final VoidCallback onApri;

  @override
  State<_SchedaBrano> createState() => _SchedaBranoState();
}

class _SchedaBranoState extends State<_SchedaBrano> {
  bool _sopra = false;

  Future<void> _menu() async {
    final b = widget.brano;
    if (!b.importato) return;
    final scelta = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(b.titolo, style: Theme.of(c).textTheme.titleLarge), subtitle: b.autore.isEmpty ? null : Text(b.autore)),
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Rinominare'), onTap: () => Navigator.pop(c, 'rinomina')),
          if (b.correggibile)
            ListTile(
              leading: const Icon(Icons.edit_note_rounded),
              title: Text(b.correzione != null ? 'Continuare la correzione' : 'Correggere'),
              subtitle: const Text('Le modifiche vengono salvate nello spartito'),
              onTap: () => Navigator.pop(c, 'correggi'),
            ),
          if (b.correzione != null)
            ListTile(leading: const Icon(Icons.restore), title: const Text('Tornare alla lettura originale'), onTap: () => Navigator.pop(c, 'ripristina')),
          ListTile(leading: const Icon(Icons.save_alt_outlined), title: const Text('Salvare una copia del file…'), subtitle: Text(b.file), onTap: () => Navigator.pop(c, 'salva')),
          if (Platform.isMacOS || Platform.isWindows)
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: Text(Platform.isMacOS ? 'Mostrare nel Finder' : 'Mostrare in Esplora file'),
              onTap: () => Navigator.pop(c, 'mostra'),
            ),
          ListTile(leading: const Icon(Icons.delete_outline), title: const Text('Rimuovere dalla biblioteca'), onTap: () => Navigator.pop(c, 'rimuovi')),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (!mounted) return;
    if (scelta == 'rinomina') await _rinomina();
    if (scelta == 'correggi') {
      // si riprende la correzione già iniziata, se c'è
      final gia = b.correzione != null && await (await Composizioni.istanza.file(b.correzione!)).exists();
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => gia
            ? EditorSchermata(id: b.correzione!, originale: b.originaleServer, brano: b)
            : EditorSchermata(id: Composizioni.istanza.nuovoId(), da: b.percorsoServer, originale: b.originaleServer, brano: b),
      ));
    }
    if (scelta == 'ripristina') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Tornare alla lettura originale?'),
          content: const Text('Le correzioni fatte su questo spartito andranno perse.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ripristinare')),
          ],
        ),
      );
      if (ok == true) await Biblioteca.istanza.ripristinaLettura(b);
    }
    if (scelta == 'rimuovi') await _rimuovi();
    if (scelta == 'salva' || scelta == 'mostra') {
      final percorso = p.join((await Biblioteca.istanza.cartellaImportati()).path, b.file);
      if (scelta == 'mostra') {
        if (Platform.isMacOS) {
          await Process.run('open', ['-R', percorso]);
        } else {
          await Process.run('explorer', ['/select,', percorso]);
        }
      } else {
        await salvaFileConNome(b.file, base64Encode(await File(percorso).readAsBytes()));
      }
    }
  }

  Future<void> _rinomina() async {
    final b = widget.brano;
    final titolo = TextEditingController(text: b.titolo);
    final autore = TextEditingController(text: b.autore);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Rinominare lo spartito'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: titolo,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Titolo'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: autore,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Autore'),
            onSubmitted: (_) => Navigator.pop(c, true),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvare')),
        ],
      ),
    );
    if (ok == true) await Biblioteca.istanza.rinomina(b, titolo.text, autore.text);
  }

  Future<void> _rimuovi() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Rimuovere «${widget.brano.titolo}»?'),
        content: const Text('Lo spartito verrà tolto dalla biblioteca di Musicalia. Il file originale non viene toccato.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Rimuovi')),
        ],
      ),
    );
    if (ok == true) await Biblioteca.istanza.elimina(widget.brano);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.brano;
    final t = Theme.of(context).textTheme;
    final schema = Theme.of(context).colorScheme;
    final scuro = Theme.of(context).brightness == Brightness.dark;
    final strumento = Catalogo.istanza.perId(b.strumento);
    return MouseRegion(
      onEnter: (_) => setState(() => _sopra = true),
      onExit: (_) => setState(() => _sopra = false),
      child: AnimatedScale(
        scale: _sopra ? 1.02 : 1,
        duration: const Duration(milliseconds: 180),
        child: GestureDetector(
          onTap: widget.onApri,
          onLongPress: _menu,
          onSecondaryTap: _menu,
          child: Container(
            decoration: BoxDecoration(
              color: scuro ? Colori.noceCarta : Colori.carta,
              borderRadius: BorderRadius.circular(18),
              boxShadow: ombraCarta(context),
              border: Border.all(color: schema.outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 104,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: scuro ? [const Color(0xFF3A2D22), Colori.noceCarta] : [const Color(0xFFF4EBD8), Colori.carta],
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                  child: PentagrammaDecorativo(seme: b.titolo, colore: scuro ? Colori.avorioTesto : Colori.inchiostro),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(b.titolo, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.titleLarge),
                        const SizedBox(height: 3),
                        Text(b.autore.isEmpty ? 'Autore non indicato' : b.autore,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyMedium?.copyWith(color: schema.onSurfaceVariant)),
                        const Spacer(),
                        Row(
                          children: [
                            Icon(Icons.music_note, size: 15, color: schema.primary),
                            const SizedBox(width: 4),
                            Flexible(child: Text(strumento?.nome ?? 'Pianoforte', overflow: TextOverflow.ellipsis, style: t.bodySmall)),
                            const Spacer(),
                            if (b.dettaglio.isNotEmpty)
                              Flexible(
                                child: Text(b.dettaglio,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.right,
                                    style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Vuoto extends StatelessWidget {
  const _Vuoto({required this.onImporta});
  final VoidCallback onImporta;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final schema = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: schema.primary.withValues(alpha: 0.4)),
        color: schema.surface.withValues(alpha: 0.5),
      ),
      child: Row(
        children: [
          Image.asset('assets/img/chiave.png', height: 58, color: schema.primary),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('La tua biblioteca è ancora vuota', style: t.titleLarge),
                const SizedBox(height: 4),
                Text('Importare uno spartito PDF o MusicXML, oppure cercarlo nell\'archivio.', style: t.bodyMedium?.copyWith(color: schema.onSurfaceVariant)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(onPressed: onImporta, child: const Text('Importa')),
        ],
      ),
    );
  }
}
