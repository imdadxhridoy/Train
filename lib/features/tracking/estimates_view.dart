import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/timetable.dart';
import '../../domain/entities/train.dart';
import '../../shared/l10n/generated/app_localizations.dart';
import '../../shared/providers.dart';
import '../../shared/utils/formatters.dart';

/// Grey "EST" colour: deliberately unlike LIVE (red) and DEMO (purple).
Color estimateColor(BuildContext context) => Theme.of(context).colorScheme.outline;

String estimateTitle(WidgetRef ref, Fmt fmt, String number) {
  final e = (ref.read(timetableProvider).value ?? const <TimetableEntry>[])
      .where((e) => e.trainNumber == number)
      .firstOrNull;
  if (e == null) return fmt.digits(number);
  final lang = ref.read(languageProvider);
  return '${fmt.digits(number)} · ${(lang == 'bn' && e.nameBn != null) ? e.nameBn! : e.nameEn}';
}

class EstimateBadge extends StatelessWidget {
  const EstimateBadge({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = estimateColor(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        border: Border.all(color: c),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: TextStyle(color: c, fontSize: 10, fontWeight: FontWeight.w800)),
    );
  }
}

/// List section with every train that should be running now per timetable.
class EstimatesSection extends ConsumerWidget {
  const EstimatesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final fmt = Fmt(ref.watch(languageProvider));
    final list = ref.watch(scheduledEstimatesProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 16),
      Text(l.estimateTitle, style: theme.textTheme.titleMedium),
      const SizedBox(height: 4),
      Text(l.estimateNote, style: theme.textTheme.bodySmall),
      const SizedBox(height: 8),
      if (list.isEmpty)
        Padding(padding: const EdgeInsets.all(8), child: Text(l.estimateNone))
      else
        for (final t in list) EstimateCard(train: t, fmt: fmt),
    ]);
  }
}

class EstimateCard extends ConsumerWidget {
  const EstimateCard({super.key, required this.train, required this.fmt});
  final TrainPosition train;
  final Fmt fmt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final lang = ref.watch(languageProvider);
    final net = ref.watch(networkProvider);
    String name(String? k) => k == null ? '' : (net.station(k)?.displayName(lang) ?? k);
    final t = train;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: estimateColor(context),
          child: const Icon(Icons.schedule, color: Colors.white),
        ),
        title: Row(children: [
          Flexible(
            child: Text(estimateTitle(ref, fmt, t.id),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 8),
          EstimateBadge(text: l.estimateBadge),
        ]),
        subtitle: Text(
            '${name(t.originKey)} → ${name(t.destinationKey)}\n'
            '${l.trainProgress(fmt.digits(((t.progress ?? 0) * 100).round()))} · '
            '${l.estimateDue(fmt.clock(t.timestamp).substring(0, 5))}'),
        isThreeLine: true,
        trailing: IconButton(
          tooltip: l.showOnMap,
          icon: const Icon(Icons.map),
          onPressed: () {
            ref.read(homeTabProvider.notifier).go(HomeTab.map);
            ref.read(mapCommandProvider.notifier).send(MapCommand.focus(t.position, zoom: 10));
          },
        ),
      ),
    );
  }
}

/// Small sheet when an estimate marker is tapped on the map.
Future<void> showEstimateSheet(BuildContext context, TrainPosition train) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => Consumer(builder: (context, ref, _) {
        final l = AppLocalizations.of(context);
        final fmt = Fmt(ref.watch(languageProvider));
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              EstimateCard(train: train, fmt: fmt),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(l.estimateNote, style: Theme.of(context).textTheme.bodySmall),
              ),
            ]),
          ),
        );
      }),
    );
