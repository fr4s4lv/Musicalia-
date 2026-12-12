import 'dart:io';

import 'package:flutter/material.dart';

import '../servizi/strumenti.dart';

/// Come leggere un PDF: quante letture per le pagine dubbie e a che risoluzione.
class SceltaLettura {
  const SceltaLettura(this.letture, this.dpi);
  final int letture;
  final int dpi;

  static SceltaLettura get predefinita => SceltaLettura(Impostazioni.istanza.letture.value, Impostazioni.istanza.risoluzione.value);

  static List<(int, String, String)> get risoluzioni => Platform.isIOS
      ? const [(200, 'Rapida', '200 dpi'), (240, 'Standard', '240 dpi'), (300, 'Alta', '300 dpi, più memoria')]
      : const [(240, 'Rapida', '240 dpi'), (300, 'Standard', '300 dpi'), (360, 'Alta', '360 dpi')];

  /// Chiede le opzioni prima della lettura (se così impostato). Null se si annulla.
  static Future<SceltaLettura?> chiedi(BuildContext context, {int pdf = 1}) async {
    if (!Impostazioni.istanza.chiediAllaLettura.value) return predefinita;
    return showDialog<SceltaLettura>(context: context, builder: (_) => _Finestra(pdf: pdf));
  }
}

class _Finestra extends StatefulWidget {
  const _Finestra({required this.pdf});
  final int pdf;

  @override
  State<_Finestra> createState() => _FinestraState();
}

class _FinestraState extends State<_Finestra> {
  late int _letture = Impostazioni.istanza.letture.value;
  late int _dpi = Impostazioni.istanza.risoluzione.value;
  bool _ricorda = false;

  @override
  void initState() {
    super.initState();
    final valori = SceltaLettura.risoluzioni.map((r) => r.$1).toList();
    if (!valori.contains(_dpi)) _dpi = valori[1];
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text(widget.pdf > 1 ? 'Lettura di ${widget.pdf} PDF' : 'Lettura del PDF'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Precisione', style: t.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('Normale')),
                ButtonSegment(value: 2, label: Text('Accurata')),
                ButtonSegment(value: 3, label: Text('Massima')),
              ],
              selected: {_letture},
              onSelectionChanged: (s) => setState(() => _letture = s.first),
            ),
            const SizedBox(height: 6),
            Text(
              switch (_letture) {
                1 => 'Una lettura per pagina: la più rapida.',
                2 => 'Le pagine con battute dubbie vengono rilette e si tiene, battuta per battuta, la versione migliore.',
                _ => 'Le pagine dubbie vengono lette tre volte: la più precisa e la più lenta.',
              },
              style: t.bodySmall,
            ),
            const SizedBox(height: 18),
            Text('Risoluzione', style: t.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: [for (final r in SceltaLettura.risoluzioni) ButtonSegment(value: r.$1, label: Text(r.$2), tooltip: r.$3)],
              selected: {_dpi},
              onSelectionChanged: (s) => setState(() => _dpi = s.first),
            ),
            const SizedBox(height: 6),
            Text(
              '${SceltaLettura.risoluzioni.firstWhere((r) => r.$1 == _dpi).$3}. '
              'Una risoluzione più alta aiuta con le stampe piccole o fitte, ma richiede più tempo'
              '${Platform.isIOS ? ' e più memoria' : ''}.',
              style: t.bodySmall,
            ),
            const SizedBox(height: 10),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _ricorda,
              onChanged: (v) => setState(() => _ricorda = v ?? false),
              title: const Text('Usare sempre queste scelte senza chiedere'),
              subtitle: const Text('Si possono cambiare nelle Impostazioni'),
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annulla')),
        FilledButton(
          onPressed: () async {
            final i = Impostazioni.istanza;
            await i.impostaLetture(_letture);
            await i.impostaRisoluzione(_dpi);
            if (_ricorda) await i.impostaChiedi(false);
            if (context.mounted) Navigator.pop(context, SceltaLettura(_letture, _dpi));
          },
          child: const Text('Leggere'),
        ),
      ],
    );
  }
}
