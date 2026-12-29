import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../data/bubble.dart';
import '../data/variants.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/online.dart';
import '../state/player.dart';
import 'bubble_line.dart';
import 'dive_share_stub.dart'
    if (dart.library.io) 'dive_share_io.dart'
    if (dart.library.js_interop) 'dive_share_web.dart';
import 'sheets.dart' show FishIcon;
import 'theme.dart';

/// Ouvre l'aperçu de la carte de fin de plongée au format du jeu (avec la bulle éventuelle) pour la partager.
Future<void> showDiveShareCard(
  BuildContext context, {
  required double depth,
  required List<Catch> catches,
  required Map<String, num> gains,
  required double mult,
  bool wanderer = false,
  int bubble = -1,
}) {
  Feel.play(Sfx.clic);
  final key = GlobalKey();
  var busy = false;
  final best = catches.isEmpty
      ? null
      : ([...catches]..sort((a, b) {
          final ra = a.species.boss ? 2 : (a.isNew ? 1 : 0);
          final rb = b.species.boss ? 2 : (b.isNew ? 1 : 0);
          return ra != rb ? rb - ra : b.value.compareTo(a.value);
        }))
          .first;
  final fishGold = catches.fold<double>(0, (a, c) => a + c.value);
  final name = Online.instance.playerName;
  final bt = bubble >= 0 && bubble < bubbleTiers.length ? bubbleTiers[bubble] : null;

  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xCC03111F),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 22),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            RepaintBoundary(
              key: key,
              child: Container(
                width: 320,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                decoration: BoxDecoration(
                  color: Sea.cream,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: bt?.color ?? Sea.border, width: 4),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('Fishing Evolved', style: Sea.titleStyle.copyWith(fontSize: 22)),
                  const SizedBox(height: 2),
                  Text(
                    depth > 0
                        ? tr('PLONGÉE TERMINÉE · ${depth.round()} M', 'DIVE COMPLETE · ${depth.round()} M')
                        : tr('PLONGÉE TERMINÉE', 'DIVE COMPLETE'),
                    style: const TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w800, letterSpacing: 1.2, fontSize: 11.5),
                  ),
                  if (bt != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: bt.color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: bt.color, width: 2),
                      ),
                      child: BubbleLine(bubble, fishGold),
                    ),
                  ],
                  if (best != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                      decoration: Sea.row(0, rare: best.worthReveal || best.species.boss),
                      child: Column(children: [
                        SizedBox(
                          height: 86,
                          child: FishIcon(species: best.species, size: 132, variant: best.variant, mutation: best.mutation),
                        ),
                        const SizedBox(height: 4),
                        Text(best.fullName, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontSize: 16, fontWeight: FontWeight.w900)),
                        Text(
                          '${best.species.rarity.label} · ${best.sizeCm >= 100 ? '${(best.sizeCm / 100).toStringAsFixed(2).dec} m' : '${best.sizeCm.round()} cm'}',
                          style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                        if (best.variant != Variant.normal)
                          Text(best.variant.label, style: TextStyle(color: deepTint(best.variant.color), fontWeight: FontWeight.w900, fontSize: 11.5)),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: Sea.row(1),
                    child: Column(children: [
                      Wrap(alignment: WrapAlignment.center, spacing: 14, runSpacing: 6, children: [
                        for (final MapEntry(key: k, value: v) in gains.entries)
                          if (v > 0 || k == 'coin')
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              GameIcon(k, size: 22),
                              const SizedBox(width: 4),
                              Text('+${shortNumber(v)}', style: const TextStyle(color: Sea.ink, fontSize: 16, fontWeight: FontWeight.w900)),
                            ]),
                      ]),
                      if (mult > 1.001) ...[
                        const SizedBox(height: 4),
                        Text(tr('Esquives ×${mult.toStringAsFixed(1).dec}', 'Dodges ×${mult.toStringAsFixed(1)}'),
                            style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 12.5)),
                      ],
                      if (wanderer) ...[
                        const SizedBox(height: 2),
                        Text(tr('Boss errant ×50', 'Roaming boss ×50'),
                            style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 12.5)),
                      ],
                    ]),
                  ),
                  const SizedBox(height: 8),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text(
                      tr('${catches.length} poisson${catches.length > 1 ? 's' : ''}', '${catches.length} fish'),
                      style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12),
                    ),
                    if (name != null && name.isNotEmpty)
                      Text(name, style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 12)),
                  ]),
                  const SizedBox(height: 3),
                  const Text(
                    'fishing.snibaw.com',
                    style: TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w800, fontSize: 10.5),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            RopeButton(
              label: busy ? tr('Partage…', 'Sharing…') : tr('Partager l\'image', 'Share image'),
              width: 240,
              height: 52,
              fontSize: 17,
              color: Sea.teal,
              shadow: Sea.tealShadow,
              onTap: busy
                  ? null
                  : () async {
                      set(() => busy = true);
                      try {
                        final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
                        if (boundary != null) {
                          final img = await boundary.toImage(pixelRatio: 2.5);
                          final data = await img.toByteData(format: ui.ImageByteFormat.png);
                          if (data != null) {
                            final extra = bt != null ? ' (${depth.round()} m, ${bt.name.text})' : ' (${depth.round()} m)';
                            final msg = tr(
                              'J\'ai pêché un poisson génial sur fishing.snibaw.com$extra, rejoins-moi !',
                              'I caught an awesome fish on fishing.snibaw.com$extra, join me!',
                            );
                            await sharePngBytes(data.buffer.asUint8List(), msg);
                          }
                        }
                      } finally {
                        if (ctx.mounted) set(() => busy = false);
                      }
                    },
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Fermer', 'Close'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
            ),
          ]),
        ),
      ),
    ),
  );
}
