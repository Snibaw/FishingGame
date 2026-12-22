import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/species.dart';
import '../data/variants.dart';
import '../game/fish_painter.dart';
import '../state/player.dart';
import 'theme.dart';

/// Une case de l'exemple : la forme montrée, sa rareté et ce qu'elle rapporte.
class _Form {
  const _Form(this.label, this.chance, this.gain, {this.variant = Variant.normal, this.mutation = Mutation.aucune});
  final String label;
  final double chance;
  final double gain;
  final Variant variant;
  final Mutation mutation;
}

String _mult(double m) => m >= 10 ? '×${m.round()}' : '×${m.toStringAsFixed(1).replaceAll('.0', '').dec}';

/// « Exemple d'espèce et de variante » (à la place de l'ancien aquarium) : une seule espèce, la sardine,
/// montrée dans toutes ses variantes et toutes ses mutations, pour savoir quoi chercher en plongée.
/// Une seule espèce, pour ne rien dévoiler des autres.
Future<void> showAquarium(BuildContext context, Player player) {
  final s = allSpecies.first;
  final forms = [
    for (final v in Variant.values)
      _Form(v.label, v == Variant.normal ? 1 : v.chance, variantValue(s, v) / s.value, variant: v),
  ];
  final mutations = [
    _Form(tr('Normale', 'Normal'), 1, 1),
    for (final m in Mutation.values.where((m) => m != Mutation.aucune)) _Form(m.label, m.chance, m.valueMult, mutation: m),
  ];
  Widget grid(List<_Form> list) => GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.25,
        children: [for (final f in list) _FormTile(species: s, form: f)],
      );
  return showWoodSheet(
    context: context,
    wallet: false,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.88),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Exemple d\'espèce et de variante', 'Species and variant example'), style: Sea.titleStyle)),
            const SizedBox(height: 4),
            Text(tr('Toutes les formes qu\'un poisson peut prendre, ici sur une sardine. La chance est celle de chaque poisson qui apparaît.', 'Every form a fish can take, shown here on a sardine. The odds are for each fish that appears.'),
                style: TextStyle(color: Sea.inkSoft)),
            const SizedBox(height: 12),
            Text(tr('Variantes', 'Variants'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Sea.title)),
            const SizedBox(height: 6),
            grid(forms),
            const SizedBox(height: 14),
            const Text('Mutations', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Sea.title)),
            const SizedBox(height: 2),
            Text(tr('Elles se cumulent avec une variante.', 'They stack with a variant.'), style: TextStyle(color: Sea.inkSoft)),
            const SizedBox(height: 6),
            grid(mutations),
          ]),
        ),
      ),
    ),
  );
}

class _FormTile extends StatefulWidget {
  const _FormTile({required this.species, required this.form});
  final Species species;
  final _Form form;

  @override
  State<_FormTile> createState() => _FormTileState();
}

class _FormTileState extends State<_FormTile> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 60))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.form;
    final rare = f.chance < 1;
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0E5C7E),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Sea.border, width: 2),
      ),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      child: Column(children: [
        Text(f.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
        Expanded(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(size: Size.infinite, painter: _FormPainter(widget.species, f, _c.value * 60)),
          ),
        ),
        Text(rare ? tr('1 poisson sur ${(1 / f.chance).round()}', '1 in ${(1 / f.chance).round()} fish') : tr('Le plus courant', 'The most common'),
            style: const TextStyle(color: Color(0xFFCFEFF3), fontSize: 12)),
        if (rare) Text(tr('${_mult(f.gain)} or', '${_mult(f.gain)} gold'), style: const TextStyle(color: Sea.gold, fontWeight: FontWeight.w800, fontSize: 13)),
      ]),
    );
  }
}

class _FormPainter extends CustomPainter {
  _FormPainter(this.s, this.f, this.t);
  final Species s;
  final _Form f;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    // Taille à l'échelle : un minuscule est petit, un géant déborde presque de la case.
    final base = min(size.width * 0.45, size.height * 1.4);
    final len = base * switch (f.mutation) { Mutation.geant => 1.75, Mutation.minuscule => 0.5, _ => 1.0 };
    drawFish(canvas, s, c + Offset(0, sin(t * 1.5) * 2),
        length: len, dir: 1, wobble: t * 6, variant: f.variant, mutation: f.mutation, showMouth: false);
  }

  @override
  bool shouldRepaint(_FormPainter old) => old.t != t;
}
